import Foundation

/// A single headline. Only the fields needed to render one row are stored,
/// so the on-disk cache stays small (see `CacheLimits`).
public struct NewsItem: Codable, Hashable, Identifiable, Sendable {
    public private(set) var title: String
    public let url: URL
    public let sourceID: String
    public let date: Date?
    /// Short secondary line, e.g. Hacker News points or GitHub stars and language.
    public let detail: String?
    /// The outlet's own summary or opening lines (never AI-generated), shortened for display.
    public private(set) var summary: String?
    /// The article's lead image. Only this address is cached with the headline; the image itself
    /// is downloaded as a small thumbnail by `ThumbnailStore`.
    public let imageURL: URL?
    /// Where readers discuss the story, when that isn't the story's own address (Hacker News only).
    public let discussionURL: URL?
    /// The same story at other outlets, when this copy stands in for them in a list (see `TopStories.merged(_:)`).
    public internal(set) var otherReports: [Report]?
    /// The original title and summary when this copy shows their translations (see `translated(using:)`).
    /// Only for display: it is never cached.
    public private(set) var original: Original?

    public struct Original: Hashable, Sendable {
        public let title: String
        public let summary: String?
    }

    /// The story at another outlet.
    public struct Report: Codable, Hashable, Sendable {
        public let sourceID: String
        public let url: URL
        /// See `NewsItem.discussionURL`.
        public var discussionURL: URL?

        private enum CodingKeys: String, CodingKey {
            case sourceID = "s"
            case url = "u"
            case discussionURL = "c"
        }
    }

    public var id: String { url.absoluteString }

    /// The IDs of the story at every outlet. It counts as opened when one of them was.
    public var allIDs: [String] { [id] + (otherReports ?? []).map(\.url.absoluteString) }

    /// Where readers discuss the story, here or at an outlet this copy stands in for.
    public var discussion: URL? {
        discussionURL ?? otherReports?.lazy.compactMap(\.discussionURL).first
    }

    public var source: NewsSource? { NewsSource.named(sourceID) }

    public init(title: String, url: URL, sourceID: String, date: Date? = nil, detail: String? = nil,
                summary: String? = nil, imageURL: URL? = nil, discussionURL: URL? = nil) {
        let fullTitle = title.plainText()
        self.title = fullTitle.truncated(to: CacheLimits.maxTitleLength)
        self.url = url
        self.sourceID = sourceID
        self.date = date
        self.detail = detail?.cleanedText(maxLength: CacheLimits.maxDetailLength).nonEmpty
        self.summary = summary?.summaryText(maxLength: CacheLimits.maxSummaryLength, droppingTitle: fullTitle).nonEmpty
        self.imageURL = imageURL
        self.discussionURL = discussionURL
    }

    // Single-letter keys keep the cached JSON compact. Caches written before `summary`, `imageURL` and
    // `discussionURL` existed still decode; those fields are simply nil. `original` is left out on purpose.
    private enum CodingKeys: String, CodingKey {
        case title = "t"
        case url = "u"
        case sourceID = "s"
        case date = "d"
        case detail = "x"
        case summary = "m"
        case imageURL = "i"
        case discussionURL = "c"
        case otherReports = "o"
    }
}

extension NewsItem {
    /// The texts a translation can replace: the title, unless it is a GitHub repository name, and the summary.
    public var translatableTexts: [String] {
        (source?.kind == .githubTrending ? [] : [title]) + (summary.map { [$0] } ?? [])
    }

    /// This story showing the translations in `translations` (keyed by original text) in place of its title
    /// and summary, with the originals kept in `original`. The story itself when there is nothing to replace;
    /// a "translation" that only repeats the original (a name such as "Ollama") doesn't count.
    public func translated(using translations: [String: String]) -> NewsItem {
        guard original == nil else { return self }
        func replacement(for text: String) -> String? {
            translations[text].flatMap { $0 == text ? nil : $0 }
        }
        let newTitle = translatableTexts.contains(title) ? replacement(for: title) : nil
        let newSummary = summary.flatMap(replacement(for:))
        guard newTitle != nil || newSummary != nil else { return self }
        var copy = self
        copy.original = Original(title: title, summary: summary)
        copy.title = newTitle ?? title
        copy.summary = newSummary ?? summary
        return copy
    }

    /// The story as downloaded, without translations.
    public var untranslated: NewsItem {
        guard let original else { return self }
        var copy = self
        copy.title = original.title
        copy.summary = original.summary
        copy.original = nil
        return copy
    }
}

extension URL {
    /// An http or https address with a host: the only kind of link the app opens and the only kind of picture
    /// it downloads. A feed could otherwise point a story at a local file or at another app's URL scheme.
    public var isWebAddress: Bool {
        guard let scheme = scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        return host?.isEmpty == false
    }
}
