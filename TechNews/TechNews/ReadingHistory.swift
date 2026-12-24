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
    /// Today's digest without the stories the settings hide; nil until there is one.
    private(set) var digestItems: [NewsItem]?
    private(set) var digestReadIDs: Set<String> = []

    private var isOn: Bool {
        AppGroup.defaults.object(forKey: NewsSettings.Key.dimsReadStories) as? Bool ?? true
    }

    func isRead(_ item: NewsItem) -> Bool {
        readIDs.contains(item.id) || (isOn && digestReadIDs.contains(item.id))
    }

    /// Looks up which of `items` were opened, including in the widgets since the last look.
    func reload(among items: [NewsItem]) {
        let read = isOn ? ReadStore.shared.readIDs(of: items) : []
        if read != readIDs {
            readIDs = read
        }
    }

    /// Looks up today's digest, picking it if it is due, and which of its stories were opened.
    func reloadDigest() {
        let settings = NewsSettings.load()
        let digest = TodaysDigest.current(settings: settings)
        let items = digest?.items.filter(settings.shows)
        if items != digestItems {
            digestItems = items
        }
        let read = digest.map { TodaysDigest.readIDs(of: items ?? [], in: $0, settings: settings) } ?? []
        if read != digestReadIDs {
            digestReadIDs = read
        }
    }

    /// Opening a story again restarts the days it stays dimmed.
    func markRead(_ item: NewsItem) {
        // The Daily Digest widget counts its stories also while dimming is off.
        if DigestStore.shared.mark(item.allIDs, asRead: true) {
            WidgetReloader.reloadSoon()
        }
        defer { reloadDigest() }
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
        reloadDigest()
        WidgetReloader.reloadSoon()
    }

    /// Forgets every opened story, when Settings turn dimming off or clear the cache.
    func removeAll() {
        ReadStore.shared.removeAll()
        readIDs = []
    }
}
