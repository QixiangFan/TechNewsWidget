import Foundation

/// All size limits for the on-disk cache and for downloads, in one place.
/// With these values the headline files total about 100 KB and the thumbnails at most 10 MB.
public enum CacheLimits {
    /// The largest feed or picture read from the network (the biggest feed is about 0.6 MB), so a source that
    /// sends something huge can't fill the widget's memory.
    public static let maxDownloadBytes = 4 * 1024 * 1024
    /// Stories kept per source, so one busy feed can't crowd out the rest.
    public static let maxItemsPerSource = 30
    /// Stories shown per category: three pages of the extra-large widget.
    public static let maxItemsPerCategory = 60
    public static let maxTitleLength = 120
    public static let maxDetailLength = 80
    public static let maxSummaryLength = 100
    /// Hard cap per source's file, typically 5–15 KB; items are dropped from the end until the file fits.
    public static let maxFileBytes = 32 * 1024
    /// Cached headlines and thumbnails older than this are deleted.
    public static let maxAge: TimeInterval = 3 * 24 * 60 * 60
    /// Thumbnails are JPEGs whose longer side is at most this many pixels (typically 5–20 KB each).
    public static let thumbnailMaxPixelSize = 320
    /// The lead story of the large widgets is shown about 330 points wide, so it gets a sharper copy (typically about 30 KB).
    public static let leadThumbnailMaxPixelSize = 640
    /// The extra-large widget shows its lead story up to 430 points wide (typically about 70 KB).
    public static let extraLargeLeadThumbnailMaxPixelSize = 960
    /// Hard cap for all thumbnails together; the oldest are deleted first. A page of the large widgets takes about
    /// 100 KB, so this keeps every page of several categories and turning back never downloads a picture again.
    public static let maxThumbnailBytes = 10 * 1024 * 1024
    /// Hard cap for the translations file of one language (see `TranslationStore`), typically 10–40 KB;
    /// the translations used least recently are dropped first.
    public static let maxTranslationBytes = 64 * 1024
    /// Hard cap for the record of opened stories (see `ReadStore`), about 400 of them; the stories opened
    /// longest ago are dropped first.
    public static let maxReadBytes = 16 * 1024
    /// How many stories can be saved to read later (see `SavedStore`), less than 0.5 MB. They never expire.
    public static let maxSavedStories = 500
}

/// The latest stories of one source.
public struct SourceNews: Codable, Sendable {
    /// When the source was last asked, whether or not it answered.
    public var checkedAt: Date
    /// When `items` were downloaded; nil when the source never answered.
    public var fetchedAt: Date?
    public var items: [NewsItem]
    /// How many times in a row the source didn't answer; nil when it did. Files from before this existed still decode.
    public var failures: Int?
    /// When the first of those failures happened.
    public var failingSince: Date?

    public init(checkedAt: Date, fetchedAt: Date?, items: [NewsItem], failures: Int? = nil, failingSince: Date? = nil) {
        self.checkedAt = checkedAt
        self.fetchedAt = fetchedAt
        self.items = items
        self.failures = failures
        self.failingSince = failingSince
    }
}

/// How much space the cache takes, as shown in the app's settings.
public struct CacheUsage: Equatable, Sendable {
    public var headlineBytes = 0
    public var thumbnailBytes = 0
    public var thumbnailCount = 0
    public var translationBytes = 0
    /// The record of opened stories (see `ReadStore`).
    public var readBytes = 0
    /// When the newest headlines were downloaded; nil when there are none.
    public var lastSaved: Date?

    public var totalBytes: Int { headlineBytes + thumbnailBytes + translationBytes + readBytes }

    public init() {}
}

/// Stores the last successful fetch of each source as one small JSON file, overwritten on every save. The widgets
/// and the app share the files, and every category is put together from them (see `NewsLibrary`), so a source is
/// downloaded and stored once however many widgets show it.
public struct NewsCache: Sendable {
    /// `<Caches>/TechNews`, which inside the sandboxed widget is its own container.
    public static let defaultDirectory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("TechNews", isDirectory: true)

    private static let filePrefix = "source-"
    /// Up to version 1.0 there was one file per category.
    private static let oldFilePrefix = "news-"

    private let directory: URL

    public init(directory: URL? = nil) {
        self.directory = directory ?? Self.defaultDirectory
    }

    /// The cached news of a source, or nil if there is none or it was last checked more than `CacheLimits.maxAge` ago.
    /// Stories downloaded longer ago than that are left out, in case the source has been failing since.
    public func load(_ sourceID: String, now: Date = Date()) -> SourceNews? {
        guard var news = read(fileURL(for: sourceID)), !Self.isExpired(news, now: now) else { return nil }
        if let fetchedAt = news.fetchedAt, now.timeIntervalSince(fetchedAt) >= CacheLimits.maxAge {
            news.fetchedAt = nil
            news.items = []
        }
        return news
    }

    /// Deletes every expired or unreadable file, including those of sources that are turned off, and the files of
    /// version 1.0. Returns how many were removed.
    @discardableResult
    public func removeExpired(now: Date = Date()) -> Int {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        var removed = 0
        for url in files where url.pathExtension == "json" {
            let name = url.lastPathComponent
            guard name.hasPrefix(Self.filePrefix) || name.hasPrefix(Self.oldFilePrefix) else { continue }
            if name.hasPrefix(Self.filePrefix), let news = read(url), !Self.isExpired(news, now: now) { continue }
            if (try? FileManager.default.removeItem(at: url)) != nil {
                removed += 1
            }
        }
        return removed
    }

    /// Writes the news of a source and returns the number of bytes written.
    @discardableResult
    public func save(_ news: SourceNews, for sourceID: String) throws -> Int {
        let data = try Self.encode(news)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: fileURL(for: sourceID), options: .atomic)
        return data.count
    }

    /// Encodes `news`, dropping items from the end until it fits in `CacheLimits.maxFileBytes`.
    /// Translated copies are stored as downloaded; translations live in `TranslationStore`.
    public static func encode(_ news: SourceNews) throws -> Data {
        var news = news
        news.items = news.items.prefix(CacheLimits.maxItemsPerSource).map(\.untranslated)
        var data = try encoder.encode(news)
        while data.count > CacheLimits.maxFileBytes, !news.items.isEmpty {
            news.items.removeLast(max(1, news.items.count / 10))
            data = try encoder.encode(news)
        }
        return data
    }

    /// Sizes of the headline files including the daily digest (see `DigestStore`), of the thumbnails in the `thumbs` folder (see `ThumbnailStore`), of
    /// the translations (see `TranslationStore`) and of the record of opened stories (see `ReadStore`).
    public func usage() -> CacheUsage {
        var usage = CacheUsage()
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey]
        guard let files = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: Array(keys)) else {
            return usage
        }
        for case let url as URL in files {
            guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else { continue }
            if url.pathExtension == "jpg" {
                usage.thumbnailBytes += values.fileSize ?? 0
                usage.thumbnailCount += 1
            } else if url.lastPathComponent.hasPrefix(Self.filePrefix), url.pathExtension == "json" {
                usage.headlineBytes += values.fileSize ?? 0
                // Not when the file changed: a source that didn't answer is noted in it too.
                if let fetchedAt = read(url)?.fetchedAt, fetchedAt > usage.lastSaved ?? .distantPast {
                    usage.lastSaved = fetchedAt
                }
            } else if url.lastPathComponent.hasPrefix(TranslationStore.filePrefix), url.pathExtension == "json" {
                usage.translationBytes += values.fileSize ?? 0
            } else if url.lastPathComponent == DigestStore.fileName {
                usage.headlineBytes += values.fileSize ?? 0
            } else if url.lastPathComponent == ReadStore.fileName {
                usage.readBytes += values.fileSize ?? 0
            }
        }
        return usage
    }

    /// Deletes every cached headline, thumbnail and translation, and the record of opened stories.
    /// Returns false if something could not be deleted.
    @discardableResult
    public func removeAll() -> Bool {
        guard FileManager.default.fileExists(atPath: directory.path) else { return true }
        return (try? FileManager.default.removeItem(at: directory)) != nil
    }

    private func fileURL(for sourceID: String) -> URL {
        directory.appendingPathComponent("\(Self.filePrefix)\(sourceID).json")
    }

    private func read(_ url: URL) -> SourceNews? {
        (try? Data(contentsOf: url)).flatMap { try? Self.decoder.decode(SourceNews.self, from: $0) }
    }

    private static func isExpired(_ news: SourceNews, now: Date) -> Bool {
        now.timeIntervalSince(news.checkedAt) >= CacheLimits.maxAge
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        // Store "https://a/b" rather than "https:\/\/a\/b".
        encoder.outputFormatting = .withoutEscapingSlashes
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }()
}
