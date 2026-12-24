import SwiftUI

@main
struct TechNewsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        // The pages' names are at the top of the window, so the title bar only keeps the buttons.
        .windowToolbarStyle(.unified(showsTitle: false))
        .defaultSize(width: 1120, height: 800)
        .commands {
            CommandGroup(replacing: .help) {
                HelpCommands()
            }
        }

        Settings {
            SettingsView()
        }
    }
}

/// The Help menu: the welcome sheet again, and the project's page.
private struct HelpCommands: View {
    @AppStorage(WelcomeView.shownKey) private var welcomeShown = false

    var body: some View {
        Button("How to Add the Widget") {
            welcomeShown = false
        }
        Button("TechNews on GitHub") {
            NSWorkspace.shared.open(UpdateChecker.repository)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        AppearanceOption.saved.apply()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        AppLocation.askToMoveIfNeeded()
        UpdateChecker.shared.checkIfDue()
    }

    // A single-window reader: closing the window should quit, not linger in the Dock.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
