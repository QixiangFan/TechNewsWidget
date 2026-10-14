#!/bin/bash
# Installs or updates TechNews: downloads the latest disk image from GitHub Releases, checks that the app is
# signed by the TechNews developer, copies it into /Applications and opens it. Run it from Terminal:
#
#     curl -fsSL https://raw.githubusercontent.com/QixiangFan/TechNewsWidget/main/install.sh | bash
#
# Files that curl downloads aren't marked as downloaded from the internet, so macOS doesn't stop the first
# launch of TechNews (it isn't notarized by Apple). Running the command again installs the newest version.
# Set TECHNEWS_DMG to another URL or to a local file to install that disk image instead.
set -euo pipefail

team="75QZKUC6RZ"
source="${TECHNEWS_DMG:-https://github.com/QixiangFan/TechNewsWidget/releases/latest/download/TechNews.dmg}"
work=$(mktemp -d)
mount="$work/volume"
cleanup() {
    hdiutil detach -quiet "$mount" 2> /dev/null || true
    rm -rf "$work"
}
trap cleanup EXIT

echo "==> Downloading TechNews"
if [ -f "$source" ]; then
    cp "$source" "$work/TechNews.dmg"
else
    curl -fL --progress-bar "$source" -o "$work/TechNews.dmg"
fi

echo "==> Checking who signed it"
mkdir "$mount"
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mount" "$work/TechNews.dmg"
app="$mount/TechNews.app"
# The certificate must be one Apple issued to the TechNews developer's team, so a copy that someone changed or
# signed again fails here.
if ! codesign --verify --deep --strict -R="anchor apple generic and certificate leaf[subject.OU] = \"$team\"" "$app"; then
    signer=$(codesign -dv "$app" 2>&1 | sed -n 's/^TeamIdentifier=//p')
    echo "error: this TechNews.app isn't signed by the TechNews developer (team ${signer:-none}, not $team)." \
        "Nothing was installed." >&2
    exit 1
fi

echo "==> Installing into /Applications"
if [ ! -w /Applications ]; then
    echo "error: this account can't write to /Applications. Ask an administrator, or drag TechNews.app there from the disk image." >&2
    exit 1
fi
# Quit TechNews and its widget so the new copy starts fresh. Settings and the widget cache stay where they are.
pkill -x TechNews 2> /dev/null || true
pkill -x NewsWidget 2> /dev/null || true
sleep 1
rm -rf /Applications/TechNews.app
ditto "$app" /Applications/TechNews.app

echo "==> Opening TechNews $(defaults read /Applications/TechNews.app/Contents/Info CFBundleShortVersionString)"
open /Applications/TechNews.app
