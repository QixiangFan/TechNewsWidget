import CryptoKit
import Foundation

/// Machine translations of headlines and summaries, so the widget and the app translate each text only once.
/// One small JSON file per language sits next to the cached headlines ("translations-zh.json" for Chinese).
///
/// Entries are keyed by a hash of the text they translate rather than by story, so a story keeps its
/// translation in every category and the file holds no copy of the original. Entries that no list has
/// shown for `CacheLimits.maxAge` are dropped, and the file is capped at `CacheLimits.maxTranslationBytes`
/// by dropping the translations used least recently.
public struct TranslationStore: Sendable {
    /// File names start with this, so `NewsCache.usage()` can count them.
    static let filePrefix = "translations-"

    private let fileURL: URL

    /// `language` is the language translated into.
    public init(directory: URL? = nil, language: Locale.Language) {
        fileURL = (directory ?? NewsCache.defaultDirectory)
            .appendingPathComponent("\(Self.filePrefix)\(language.minimalIdentifier).json")
    }

    /// The stored translations of `texts`, keyed by text. Texts without one are left out.
    public func translations(for texts: some Sequence<String>) -> [String: String] {
        let byKey = Dictionary(load().map { ($0.key, $0.translation) }, uniquingKeysWith: { first, _ in first })
        var result: [String: String] = [:]
        for text in texts {
            if let translation = byKey[Self.key(for: text)] {
                result[text] = translation
            }
        }
        return result
    }

    /// Adds `translations` (keyed by original text), marks them and `shownTexts` as used now, drops entries
    /// unused for `CacheLimits.maxAge`, and writes the file within `CacheLimits.maxTranslationBytes`.
    /// Returns the number of bytes written.
    @discardableResult
    public func save(_ translations: [String: String], shownTexts: some Sequence<String> = [], now: Date = Date()) throws -> Int {
        // Whole seconds keep the file small.
        let now = Date(timeIntervalSince1970: now.timeIntervalSince1970.rounded(.down))
        var entries = Dictionary(load().map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        for text in shownTexts {
            entries[Self.key(for: text)]?.lastUsed = now
        }
        for (text, translation) in translations {
            let key = Self.key(for: text)
            entries[key] = Entry(key: key, translation: translation, lastUsed: now)
        }
        var kept = entries.values
            .filter { now.timeIntervalSince($0.lastUsed) < CacheLimits.maxAge }
            .sorted { ($0.lastUsed, $0.key) > ($1.lastUsed, $1.key) }

        var data = try Self.encoder.encode(kept)
        while data.count > CacheLimits.maxTranslationBytes, !kept.isEmpty {
            kept.removeLast(max(1, kept.count / 10))
            data = try Self.encoder.encode(kept)
        }
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
        return data.count
    }

    /// Deletes the translations of this language. Returns false if the file exists but could not be deleted.
    @discardableResult
    public func removeAll() -> Bool {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return true }
        return (try? FileManager.default.removeItem(at: fileURL)) != nil
    }

    // MARK: Private

    private struct Entry: Codable {
        /// `TranslationStore.key(for:)` of the original text.
        let key: String
        let translation: String
        /// When a list last showed the text.
        var lastUsed: Date

        private enum CodingKeys: String, CodingKey {
            case key = "k"
            case translation = "v"
            case lastUsed = "u"
        }
    }

    /// The first 8 bytes of the text's SHA-256 digest, as 16 hex digits.
    static func key(for text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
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
