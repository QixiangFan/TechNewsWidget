import Foundation
import WidgetKit

/// Tells the widgets about changes made in the app.
enum WidgetReloader {
    private static var pendingReload: Task<Void, Never>?

    /// Reloads the widgets a moment after a setting changes, once for a burst of changes
    /// such as several sources turned off in a row.
    static func reloadSoon() {
        pendingReload?.cancel()
        pendingReload = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// Makes the widgets download every source that was last asked before `requestedAt`.
    static func refreshNow(requestedAt: Date = Date()) {
        AppGroup.defaults.set(requestedAt, forKey: NewsSettings.Key.refreshRequestedAt)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
