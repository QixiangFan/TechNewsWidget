import AppKit

/// Debug builds run from Xcode's build folder and skip the checks meant for installed copies.
enum AppBuild {
    static let isDebug: Bool = {
        #if DEBUG
        true
        #else
        false
        #endif
    }()
}

/// Where TechNews runs from. Its widgets only appear once it is installed: macOS runs an app opened straight from
/// a disk image or from Downloads at a temporary, read-only path (App Translocation), where the widgets can't
/// stay registered.
enum AppLocation {
    static var isTemporary: Bool {
        let bundle = Bundle.main.bundleURL
        if bundle.path.contains("/AppTranslocation/") {
            return true
        }
        return (try? bundle.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly ?? false
    }

    /// Asks the person to move TechNews into Applications and quits, when it runs from a temporary place.
    /// A sandboxed app can't move itself.
    static func askToMoveIfNeeded() {
        guard !AppBuild.isDebug, isTemporary else { return }
        let alert = NSAlert()
        alert.messageText = String(localized: "Move TechNews to the Applications folder first")
        alert.informativeText = String(localized: "The widgets only appear once TechNews is installed. Drag TechNews from the disk image or the Downloads folder into Applications, then open it from there.")
        alert.addButton(withTitle: String(localized: "Open Applications Folder"))
        alert.addButton(withTitle: String(localized: "Quit"))
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications", isDirectory: true))
        }
        NSApp.terminate(nil)
    }
}
