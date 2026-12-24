import AppKit
import NewsKit
import Observation

/// The stories saved to read later (see `SavedStore`), which the window shows on a page of their own. Only the app
/// changes them.
@Observable
final class SavedStories {
    static let shared = SavedStories()

    /// The one saved last first.
    private(set) var items: [NewsItem]
    /// The addresses of `items`, at every outlet.
    private var ids: Set<String>

    var isFull: Bool { items.count >= CacheLimits.maxSavedStories }

    private init() {
        let items = (try? SavedStore.shared.items()) ?? []
        self.items = items
        ids = Set(items.flatMap(\.allIDs))
    }

    func contains(_ item: NewsItem) -> Bool {
        !ids.isDisjoint(with: item.allIDs)
    }

    func add(_ item: NewsItem) {
        update { try SavedStore.shared.add(item) }
    }

    func remove(_ item: NewsItem) {
        update { try SavedStore.shared.remove(item) }
    }

    /// Shows only what is on disk: when writing fails the stories stay as they were, and the Mac beeps.
    private func update(_ change: () throws -> [NewsItem]) {
        do {
            items = try change()
            ids = Set(items.flatMap(\.allIDs))
        } catch {
            NSSound.beep()
        }
    }
}
