import Foundation

/// A subject the user made up in Settings: a name, and the words that tell which stories are about it.
public struct NewsTopic: Codable, Hashable, Identifiable, Sendable {
    /// How many the user can have. The window's tabs and the widget's menu stay easy to scan.
    public static let maxCount = 5

    public let id: String
    public var name: String
    /// Matched like the AI category's words (see `TopicMatcher`). No words match no stories.
    public var words: [String]
    /// Picks the topic's color from the app's palette.
    public var color: Int
    /// The SF Symbol of a suggested topic; nil for the user's own.
    public var symbol: String?

    public init(id: String = "topic." + UUID().uuidString, name: String, words: [String], color: Int = 0, symbol: String? = nil) {
        self.id = id
        self.name = name
        self.words = words
        self.color = color
        self.symbol = symbol
    }

    /// Topics are stored as one JSON string, which `@AppStorage` can bind to.
    public static func decode(_ stored: String) -> [NewsTopic] {
        (try? JSONDecoder().decode([NewsTopic].self, from: Data(stored.utf8))) ?? []
    }

    public static func encode(_ topics: [NewsTopic]) -> String {
        guard !topics.isEmpty, let data = try? JSONEncoder().encode(topics) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// The first color of `count` that no topic in `topics` uses yet.
    public static func freeColor(besides topics: [NewsTopic], of count: Int) -> Int {
        let used = Set(topics.map(\.color))
        return (0..<count).first { !used.contains($0) } ?? topics.count % count
    }
}

/// What a widget or the window shows: a built-in category or one of the user's topics.
public enum NewsSection: Hashable, Identifiable, Sendable {
    case category(NewsCategory)
    case topic(NewsTopic)

    /// Stays the same when a topic is renamed or gets other words.
    public var id: String {
        switch self {
        case let .category(category): category.rawValue
        case let .topic(topic): topic.id
        }
    }

    /// Topics look in every source.
    public var sources: [NewsSource] {
        switch self {
        case let .category(category): NewsSource.sources(for: category)
        case .topic: NewsSource.all
        }
    }

    /// Tells whether a story from one of `sources` belongs in the section. Read it once for a whole list: it
    /// prepares the topic's words.
    public var includes: (NewsItem) -> Bool {
        switch self {
        case let .category(category): return category.includes
        case let .topic(topic): return TopicMatcher(words: topic.words).covers
        }
    }
}
