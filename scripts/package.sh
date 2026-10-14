#!/bin/bash
# Builds TechNews for release, checks the build and wraps it in build/TechNews.dmg for GitHub Releases:
#
#     scripts/package.sh
#
# The app is signed by the project's team with automatic signing (an "Apple Development" certificate). The App
# Group "<Team ID>.com.qixiangfan.TechNews" only works for apps signed by that team, so every release must be
# signed by the same team, or an update loses the settings and the widgets' cache. The disk image isn't
# notarized; README.md explains what that means for the people installing it.
set -euo pipefail
cd "$(dirname "$0")/.."

# ".noindex" keeps Spotlight away, so it doesn't register the built app with LaunchServices again.
derived=build/DerivedData.noindex
stage=build/dmg.noindex
app=$derived/Build/Products/Release/TechNews.app
appex=$app/Contents/PlugIns/NewsWidget.appex
dmg=build/TechNews.dmg
writable=build/TechNews-writable.dmg
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

fail() {
    echo "error: $*" >&2
    exit 1
}

# Xcode registers every app it builds with LaunchServices; a second registered copy would show up as a second
# TechNews in the widget gallery.
unregister() {
    "$lsregister" -u "$1" > /dev/null 2>&1 || true
    pluginkit -r "$1/Contents/PlugIns/NewsWidget.appex" > /dev/null 2>&1 || true
}

info() {
    defaults read "$PWD/$1/Contents/Info" "$2"
}

[ -d /Volumes/TechNews ] && fail "a disk named TechNews is mounted; eject it first"

echo "==> Testing NewsKit optimized"
# A release is optimized, and the optimizer has broken code whose debug build passes every test (see FetchTests).
tests=$(mktemp)
swift test --package-path NewsKit -c release -Xswiftc -enable-testing > "$tests" 2>&1 ||
    { tail -30 "$tests" >&2; fail "NewsKit's tests fail when optimized"; }
rm -f "$tests"

echo "==> Building TechNews"
# With a development certificate Xcode also adds get-task-allow, which lets debuggers attach; a release leaves it out.
xcodebuild -project TechNews/TechNews.xcodeproj -scheme TechNews -configuration Release \
    -destination 'generic/platform=macOS' -derivedDataPath "$derived" \
    CURRENT_PROJECT_VERSION="$(git rev-list --count HEAD)" CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO -quiet clean build
unregister "$app"
version=$(info "$app" CFBundleShortVersionString)
echo "==> Checking TechNews $version ($(info "$app" CFBundleVersion))"

codesign --verify --deep --strict "$app" || fail "the app's signature doesn't verify"
team=$(codesign -dv "$app" 2>&1 | sed -n 's/^TeamIdentifier=//p')
[ -n "$team" ] && [ "$team" != "not set" ] || fail "the app isn't signed by a team; is a signing certificate installed?"
entitlements=$(mktemp)
for bundle in "$app" "$appex"; do
    name=$(basename "$bundle")
    [ "$(codesign -dv "$bundle" 2>&1 | sed -n 's/^TeamIdentifier=//p')" = "$team" ] ||
        fail "$name isn't signed by team $team like the app"
    codesign -d --entitlements - --xml "$bundle" > "$entitlements" 2> /dev/null
    group=$(/usr/libexec/PlistBuddy -c "Print :com.apple.security.application-groups:0" "$entitlements" 2> /dev/null || true)
    [ "$group" = "$team.com.qixiangfan.TechNews" ] ||
        fail "$name's App Group is \"$group\", not $team.com.qixiangfan.TechNews"
    debuggable=$(/usr/libexec/PlistBuddy -c "Print :com.apple.security.get-task-allow" "$entitlements" 2> /dev/null || true)
    [ "$debuggable" != "true" ] || fail "$name lets debuggers attach (get-task-allow); a release must not"
    # macOS only loads a widget extension that is sandboxed; both need to reach the news sources.
    for entitlement in com.apple.security.app-sandbox com.apple.security.network.client; do
        [ "$(/usr/libexec/PlistBuddy -c "Print :$entitlement" "$entitlements" 2> /dev/null || true)" = "true" ] ||
            fail "$name lacks the $entitlement entitlement"
    done
    # Translation.framework only arrived in macOS 14.4, so it must be weak-linked for the app to launch on 14.0–14.3.
    links=$(otool -l "$bundle/Contents/MacOS/$(info "$bundle" CFBundleExecutable)" | grep -B2 'Translation.framework' || true)
    case "$links" in
        *LC_LOAD_DYLIB*) fail "$name links Translation strongly, so it wouldn't launch before macOS 14.4" ;;
    esac
done
rm -f "$entitlements"
minimum=$(info "$app" LSMinimumSystemVersion)
[ "$minimum" = "14.0" ] || fail "LSMinimumSystemVersion is $minimum, not 14.0"
echo "    signed by team $team, macOS $minimum or later, $(lipo -archs "$app/Contents/MacOS/TechNews")"

echo "==> Making the disk image"
rm -rf "$stage" "$dmg" "$writable"
mkdir -p "$stage/.background"
ditto "$app" "$stage/TechNews.app"
ln -s /Applications "$stage/Applications"
swift tools/dmg/make-background.swift "$stage/.background"
tiffutil -cathidpicheck "$stage/.background/background.png" "$stage/.background/background@2x.png" \
    -out "$stage/.background/background.tiff" > /dev/null 2>&1
rm "$stage/.background/"*.png
hdiutil create -quiet -volname TechNews -srcfolder "$stage" -fs HFS+ -format UDRW -ov "$writable"
hdiutil attach -quiet -readwrite -noverify -noautoopen "$writable"
volume=/Volumes/TechNews
[ -d "$volume" ] || fail "the writable disk image didn't mount at $volume"

# Lays out the window to match tools/dmg/make-background.swift: 640 × 440 points under the title bar, TechNews at
# (160, 196) and Applications at (480, 196). The first run asks for permission to control Finder.
if osascript > /dev/null <<'EOF'
tell application "Finder"
    tell disk "TechNews"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {200, 120, 840, 588}
        set options to the icon view options of container window
        set arrangement of options to not arranged
        set icon size of options to 128
        set text size of options to 13
        set background picture of options to file ".background:background.tiff"
        set position of item "TechNews.app" of container window to {160, 196}
        set position of item "Applications" of container window to {480, 196}
        close
        open
        update without registering applications
        delay 1
        close
    end tell
end tell
EOF
then
    echo "    laid out the Finder window"
else
    echo "warning: Finder couldn't lay out the window, so the disk image opens with Finder's default layout." >&2
    echo "         Allow this app to control Finder in System Settings › Privacy & Security › Automation." >&2
fi
# The disk's own icon. It goes in last: hdiutil leaves .VolumeIcon.icns out of -srcfolder, and Finder's update
# above deletes it again.
cp "$app/Contents/Resources/AppIcon.icns" "$volume/.VolumeIcon.icns"
SetFile -a C "$volume"
unregister "$volume/TechNews.app"
rm -rf "$volume/.fseventsd"
sync
hdiutil detach -quiet "$volume"
hdiutil convert -quiet "$writable" -format UDZO -imagekey zlib-level=9 -o "$dmg"
rm -f "$writable"
rm -rf "$stage"

echo "==> $dmg: TechNews $version, $(du -h "$dmg" | cut -f1 | tr -d ' ')"
echo "    SHA-256 $(shasum -a 256 "$dmg" | cut -d' ' -f1)"
