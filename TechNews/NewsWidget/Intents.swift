import AppIntents
import AppKit
import NewsKit
import WidgetKit

/// Category choices shown when the user edits a widget.
enum CategoryOption: String, AppEnum {
    case all
    case ai
    case chinese
    case english
    case hackerNews
    case github
    /// One of the user's own, picked with `SelectCategoryIntent.topic`.
    case topic

    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Category")
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .all: "All",
        .ai: "AI",
        .chinese: "Chinese Media",
        .english: "English Media",
        .hackerNews: "Hacker News",
        .github: "GitHub Trending",
        .topic: "Custom Topic",
    ]
}

/// One of the user's topics, in the menu that appears for "Custom Topic".
struct TopicEntity: AppEntity {
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Topic")
    static var defaultQuery = TopicQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(_ topic: NewsTopic) {
        id = topic.id
        name = topic.name
    }
}

struct TopicQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [TopicEntity] {
        NewsSettings.load().topics.filter { identifiers.contains($0.id) }.map(TopicEntity.init)
    }

    func suggestedEntities() async throws -> [TopicEntity] {
        NewsSettings.load().topics.map(TopicEntity.init)
    }

    func defaultResult() async -> TopicEntity? {
        NewsSettings.load().topics.first.map(TopicEntity.init)
    }
}

/// How much of each story the widget shows.
enum StyleOption: String, AppEnum {
    /// Pictures, summaries and a lead story; fewer stories per page.
    case rich
    /// Titles only, as many as fit.
    case headlines

    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "Style")
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .rich: "Headlines & Images",
        .headlines: "Headlines Only",
    ]
}

/// Per-widget configuration: which category of headlines to show, and how.
struct SelectCategoryIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Select Category" }
    static var description: IntentDescription { "Choose which headlines this widget shows." }

    @Parameter(title: "Category", default: .all)
    var category: CategoryOption

    @Parameter(title: "Topic")
    var topic: TopicEntity?

    @Parameter(title: "Style", default: .rich)
    var style: StyleOption

    /// Asks for the topic only where it is used.
    static var parameterSummary: some ParameterSummary {
        When(\.$category, .equalTo, .topic) {
            Summary {
                \.$category
                \.$topic
                \.$style
            }
        } otherwise: {
            Summary {
                \.$category
                \.$style
            }
        }
    }

    /// What the widget shows, given the topics in Settings. A widget whose topic was deleted shows the first one
    /// that is left, and without any topics an empty one.
    func section(topics: [NewsTopic]) -> NewsSection {
        guard category == .topic else {
            return .category(NewsCategory(rawValue: category.rawValue) ?? .all)
        }
        let chosen = topics.first { $0.id == topic?.id } ?? topics.first
        return .topic(chosen ?? NewsTopic(id: "topic", name: String(localized: "Custom Topic"), words: []))
    }
}

/// The "next page" button in the widget header. Runs inside the widget extension,
/// after which WidgetKit reloads the timeline and `NewsProvider` shows the next page.
struct NextPageIntent: AppIntent {
    static var title: LocalizedStringResource { "Next Page" }
    static var isDiscoverable: Bool { false }

    /// The `NewsSection.id` of what the widget shows.
    @Parameter(title: "Section")
    var sectionID: String

    init() {}

    init(section: NewsSection) {
        sectionID = section.id
    }

    func perform() async throws -> some IntentResult {
        PageStore.turn(sectionID, by: 1)
        return .result()
    }
}

/// The "previous page" button next to it; from the first page it goes to the last.
struct PreviousPageIntent: AppIntent {
    static var title: LocalizedStringResource { "Previous Page" }
    static var isDiscoverable: Bool { false }

    /// The `NewsSection.id` of what the widget shows.
    @Parameter(title: "Section")
    var sectionID: String

    init() {}

    init(section: NewsSection) {
        sectionID = section.id
    }

    func perform() async throws -> some IntentResult {
        PageStore.turn(sectionID, by: -1)
        return .result()
    }
}

/// Tapping a headline. A plain `Link` in a macOS widget activates the containing app first,
/// so the widget extension opens the article in the default browser itself.
struct OpenArticleIntent: AppIntent {
    static var title: LocalizedStringResource { "Open Article" }
    static var isDiscoverable: Bool { false }

    @Parameter(title: "Link")
    var url: URL

    /// The `NewsSection.id` of what the widget shows.
    @Parameter(title: "Section")
    var sectionID: String

    init() {}

    init(url: URL, section: NewsSection) {
        self.url = url
        sectionID = section.id
    }

    func perform() async throws -> some IntentResult {
        // WidgetKit reloads the widget after any button; keep the current page and skip downloading.
        PageStore.reuseCacheOnce(sectionID)
        // Only web pages: the link comes from a feed.
        guard url.isWebAddress else { return .result() }
        // The reload that follows shows the story dimmed.
        if NewsSettings.load().dimsReadStories {
            ReadStore.shared.markRead([url.absoluteString])
        }
        // WidgetKit reloads the widget that was clicked; the others may show the story too.
        if DigestStore.shared.mark([url.absoluteString], asRead: true) {
            WidgetCenter.shared.reloadAllTimelines()
        }
        await MainActor.run {
            _ = NSWorkspace.shared.open(url)
        }
        return .result()
    }
}
