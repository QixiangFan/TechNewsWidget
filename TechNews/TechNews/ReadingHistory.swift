import Foundation
import NewsKit
import Observation

/// Which of the window's stories were opened, here or in a widget (see `ReadStore`), so their cards are dimmed.
/// Opening a story in the window marks it and reloads the widgets, which then dim it too; `reload(among:)` picks up
/// what the widgets marked. Does nothing while Settings turn dimming off (`NewsSettings.Key.dimsReadStories`).
@Observable
final class ReadingHistory {
    static let shared = ReadingHistory()

    private(set) var readIDs: Set<String> = []

    private var isOn: Bool {
        AppGroup.defaults.object(forKey: NewsSettings.Key.dimsReadStories) as? Bool ?? true
    }

    func isRead(_ item: NewsItem) -> Bool {
        readIDs.contains(item.id)
    }

    /// Looks up which of `items` were opened, including in the widgets since the last look.
    func reload(among items: [NewsItem]) {
        let read = isOn ? ReadStore.shared.readIDs(of: items) : []
        if read != readIDs {
            readIDs = read
        }
    }

    /// Opening a story again restarts the days it stays dimmed.
    func markRead(_ item: NewsItem) {
        // The Daily Digest widget counts its stories also while dimming is off.
        if DigestStore.shared.mark(item.allIDs, asRead: true) {
            WidgetReloader.reloadSoon()
        }
        guard isOn else { return }
        ReadStore.shared.markRead([item.id])
        // The widgets only need to hear about a story they don't dim yet.
        if readIDs.insert(item.id).inserted {
            WidgetReloader.reloadSoon()
        }
    }

    func markUnread(_ item: NewsItem) {
        guard isRead(item) else { return }
        ReadStore.shared.markUnread(item.allIDs)
        DigestStore.shared.mark(item.allIDs, asRead: false)
        readIDs.remove(item.id)
        WidgetReloader.reloadSoon()
    }

    /// Forgets every opened story, when Settings turn dimming off or clear the cache.
    func removeAll() {
        ReadStore.shared.removeAll()
        readIDs = []
    }
}
