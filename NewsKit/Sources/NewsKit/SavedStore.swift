import Foundation

/// The stories saved to read later. Unlike everything else TechNews keeps they don't expire, so they live in a folder of
/// their own that neither clearing the cache nor macOS empties. One JSON file holds what the news lists hold: title,
/// address, summary and the address of the picture, less than 1 KB per story.
public struct SavedStore: Sendable {
    public enum Failure: Error {
        /// `CacheLimits.maxSavedStories` are saved. None is dropped to make room: the user asked to keep them.
        case full
    }

    static let fileName = "saved.json"
    /// `<Application Support>/TechNews`, which inside a sandboxed app is its own container.
    public static let defaultDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("TechNews", isDirectory: true)

    private let fileURL: URL

    public init(directory: URL? = nil) {
        fileURL = (directory ?? Self.defaultDirectory).appendingPathComponent(Self.fileName)
    }

    /// The saved stories, the one saved last first. Throws when there is a file that can't be read, so it isn't
    /// mistaken for an empty one and overwritten.
    public func items() throws -> [NewsItem] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        return try JSONDecoder().decode([NewsItem].self, from: Data(contentsOf: fileURL))
    }

    /// Adds `item` as downloaded, without its translation, and returns the stories saved then. A story that is saved
    /// already, at any outlet, stays as it is.
    @discardableResult
    public func add(_ item: NewsItem) throws -> [NewsItem] {
        var items = try items()
        guard !items.contains(where: item.isSameStory) else { return items }
        guard items.count < CacheLimits.maxSavedStories else { throw Failure.full }
        items.insert(item.untranslated, at: 0)
        try write(items)
        return items
    }

    /// Removes `item`, at whichever outlet it was saved, and returns the stories that are left.
    @discardableResult
    public func remove(_ item: NewsItem) throws -> [NewsItem] {
        let items = try items()
        let left = items.filter { !item.isSameStory(as: $0) }
        if left.count < items.count {
            try write(left)
        }
        return left
    }

    private func write(_ items: [NewsItem]) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(items).write(to: fileURL, options: .atomic)
    }
}

extension NewsItem {
    /// Whether both stand for one story: they share an address, at any outlet.
    public func isSameStory(as other: NewsItem) -> Bool {
        !Set(allIDs).isDisjoint(with: other.allIDs)
    }
}
