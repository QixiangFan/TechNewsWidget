import Foundation

/// The stories the person opened, so the widgets and the app can dim them. One small JSON file sits next to
/// the cached headlines.
///
/// A story is kept by the same short hash of its ID that `TranslationStore` uses for texts, so the file holds
/// no addresses. Entries go after `CacheLimits.maxAge`, when the stories have left the cache too, and the file
/// is capped at `CacheLimits.maxReadBytes` by dropping the stories opened longest ago. Failing to write only
/// means a story isn't dimmed, so nothing here throws.
public struct ReadStore: Sendable {
    /// So `NewsCache.usage()` can count the file.
    static let fileName = "read.json"

    private let fileURL: URL

    public init(directory: URL? = nil) {
        fileURL = (directory ?? NewsCache.defaultDirectory).appendingPathComponent(Self.fileName)
    }

    /// Which of `ids` (`NewsItem.id`) were opened in the last `CacheLimits.maxAge`.
    public func readIDs(among ids: some Sequence<String>, now: Date = Date()) -> Set<String> {
        let read = Set(load().filter { Self.isFresh($0, now: now) }.map(\.key))
        return Set(ids.filter { read.contains(TranslationStore.key(for: $0)) })
    }

    /// The IDs of the stories in `items` that were opened in the last `CacheLimits.maxAge`, at any outlet.
    public func readIDs(of items: [NewsItem], now: Date = Date()) -> Set<String> {
        let read = readIDs(among: items.flatMap(\.allIDs), now: now)
        return Set(items.filter { !read.isDisjoint(with: $0.allIDs) }.map(\.id))
    }

    /// Remembers `ids` as opened now.
    public func markRead(_ ids: some Sequence<String>, now: Date = Date()) {
        let keys = Set(ids.map(TranslationStore.key(for:)))
        let openedAt = Date(timeIntervalSince1970: now.timeIntervalSince1970.rounded(.down))
        save(load().filter { !keys.contains($0.key) } + keys.map { Entry(key: $0, openedAt: openedAt) }, now: now)
    }

    /// Forgets that `ids` were opened.
    public func markUnread(_ ids: some Sequence<String>, now: Date = Date()) {
        let keys = Set(ids.map(TranslationStore.key(for:)))
        save(load().filter { !keys.contains($0.key) }, now: now)
    }

    /// Drops the stories opened more than `CacheLimits.maxAge` ago.
    public func removeExpired(now: Date = Date()) {
        let entries = load()
        if entries.contains(where: { !Self.isFresh($0, now: now) }) {
            save(entries, now: now)
        }
    }

    /// Forgets every story. Returns false if the file exists but could not be deleted.
    @discardableResult
    public func removeAll() -> Bool {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return true }
        return (try? FileManager.default.removeItem(at: fileURL)) != nil
    }

    // MARK: Private

    private struct Entry: Codable {
        /// `TranslationStore.key(for:)` of the story's ID.
        let key: String
        let openedAt: Date

        private enum CodingKeys: String, CodingKey {
            case key = "k"
            case openedAt = "t"
        }
    }

    private static func isFresh(_ entry: Entry, now: Date) -> Bool {
        now.timeIntervalSince(entry.openedAt) < CacheLimits.maxAge
    }

    /// Writes the fresh entries, newest first, within `CacheLimits.maxReadBytes`; with none left, deletes the file.
    private func save(_ entries: [Entry], now: Date) {
        var kept = entries.filter { Self.isFresh($0, now: now) }.sorted { ($0.openedAt, $0.key) > ($1.openedAt, $1.key) }
        guard !kept.isEmpty else {
            removeAll()
            return
        }
        guard var data = try? Self.encoder.encode(kept) else { return }
        while data.count > CacheLimits.maxReadBytes, kept.count > 1 {
            kept.removeLast(max(1, kept.count / 10))
            guard let smaller = try? Self.encoder.encode(kept) else { return }
            data = smaller
        }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }

    /// The entries on disk, or none when the file is missing or unreadable.
    private func load() -> [Entry] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? Self.decoder.decode([Entry].self, from: data)) ?? []
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }()
}
