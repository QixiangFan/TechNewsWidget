import Foundation
import NewsKit
import WidgetKit

struct NewsEntry: TimelineEntry {
    let date: Date
    let section: NewsSection
    let style: StyleOption
    /// Headlines on the current page only, translated where `StoryTranslation` applies.
    var items: [NewsItem]
    /// Positions in a ranked category (Hacker News), keyed by `NewsItem.id`. Counted before muted
    /// words hide any stories, so every story keeps its rank on the site.
    var ranks: [String: Int] = [:]
    /// JPEG thumbnails of `items`, keyed by `NewsItem.id` (rich style only).
    var thumbnails: [String: Data] = [:]
    /// The stories of `items` that were opened already (see `ReadStore`), which are shown dimmed. None while
    /// Settings turn that off.
    var readIDs: Set<String> = []
    /// When the headlines were downloaded; nil when nothing could be loaded.
    let fetchedAt: Date?
    /// Pages turned forward minus pages turned back since the headlines arrived, so it can pass
    /// either end. `page` is this wrapped into `0..<pageCount`; the view slides by `position`
    /// (see `PageStrip`), which keeps a turn that wraps around moving in the button's direction.
    let position: Int
    let page: Int
    let pageCount: Int
    var look = Look.standard
    /// Sample content (widget gallery), drawn redacted.
    var isPlaceholder = false
    /// Shown when there are no `items`.
    var emptyReason = EmptyReason.noNews
}

/// Supplies the widget's content. Downloads happen here, inside the sandboxed widget
/// extension, through the `NewsLibrary` that all widgets and the app share, and the pictures of the
/// page on screen are kept in `ThumbnailStore`; both live in the App Group.
/// Stories in the other language are translated here too, a few seconds' worth per refresh
/// (see `StoryTranslation`). Stories already opened are dimmed (see `ReadStore`). How often to
/// download, which sources to use, which words to hide, whether to translate and whether to dim
/// come from `NewsSettings`.
struct NewsProvider: AppIntentTimelineProvider {
    /// Retry delay after every download failed.
    static let retryInterval: TimeInterval = 15 * 60
    /// The shortest time between two downloads, and the soonest a refresh is scheduled.
    static let minimumFetchInterval: TimeInterval = 5 * 60
    /// How long a refresh may spend translating (about 0.4 seconds per text). Whatever is left is
    /// translated by another refresh `translationRetryInterval` later, which reuses the cache.
    static let translationBudget: Duration = .seconds(6)
    static let translationRetryInterval: TimeInterval = 60

    private let library = NewsLibrary.shared
    private let thumbnailStore = ThumbnailStore.shared

    func placeholder(in context: Context) -> NewsEntry {
        .sample(for: .category(.all), style: .rich, family: context.family)
    }

    func snapshot(for configuration: SelectCategoryIntent, in context: Context) async -> NewsEntry {
        let settings = NewsSettings.load()
        let section = configuration.section(topics: settings.topics)
        let style = configuration.style
        // The widget gallery needs an instant answer: cached headlines and pictures, or a redacted sample.
        if context.isPreview {
            let cached = cachedNews(section, settings: settings)
            guard !cached.items.isEmpty else {
                return .sample(for: section, style: style, family: context.family)
            }
            var entry = makeEntry(cached, section: section, style: style, settings: settings,
                                  translations: storedTranslations(of: cached, settings: settings),
                                  family: context.family, date: Date())
            if style == .rich {
                entry.thumbnails = thumbnailStore.cachedThumbnails(
                    for: entry.items, leadItemIDs: Self.leadItemIDs(of: entry, family: context.family),
                    leadMaxPixelSize: Self.leadMaxPixelSize(family: context.family))
            }
            return entry
        }
        let now = Date()
        let (news, _) = await loadNews(section, settings: settings, now: now)
        return await completeEntry(news, section: section, style: style, settings: settings, family: context.family,
                                   date: now, translationBudget: .seconds(3)).entry
    }

    func timeline(for configuration: SelectCategoryIntent, in context: Context) async -> Timeline<NewsEntry> {
        let now = Date()
        let settings = NewsSettings.load()
        let section = configuration.section(topics: settings.topics)
        let (news, downloadFailed) = await loadNews(section, settings: settings, now: now)
        let (entry, translationsLeft) = await completeEntry(
            news, section: section, style: configuration.style, settings: settings, family: context.family, date: now,
            translationBudget: Self.translationBudget)

        var nextRefresh = downloadFailed
            ? now.addingTimeInterval(Self.retryInterval)
            : max(library.nextCheck(of: settings.sources(for: section), every: settings.refreshInterval.seconds, now: now)
                      ?? now.addingTimeInterval(settings.refreshInterval.seconds),
                  now.addingTimeInterval(Self.minimumFetchInterval))
        if translationsLeft {
            nextRefresh = min(nextRefresh, now.addingTimeInterval(Self.translationRetryInterval))
        }
        return Timeline(entries: [entry], policy: .after(nextRefresh))
    }

    /// The entry with its pictures and translations. The pictures download while the stories are translated,
    /// those on this page first. `translationsLeft` is true when time ran out before every story was translated.
    private func completeEntry(_ news: NewsList, section: NewsSection, style: StyleOption, settings: NewsSettings,
                               family: WidgetFamily, date: Date,
                               translationBudget: Duration) async -> (entry: NewsEntry, translationsLeft: Bool) {
        let stored = storedTranslations(of: news, settings: settings)
        let entry = makeEntry(news, section: section, style: style, settings: settings, translations: stored,
                              family: family, date: date)
        async let thumbnails = loadThumbnails(for: entry, family: family)
        let (translations, ranOutOfTime) = await translateStories(
            news, pageItems: entry.items, settings: settings, stored: stored, budget: translationBudget,
            downloaded: news.fetchedAt == date)
        var complete = entry
        complete.items = entry.items.map { $0.translated(using: translations) }
        complete.thumbnails = await thumbnails
        return (complete, ranOutOfTime)
    }

    /// Returns the headlines to show, after downloading the sources that are turned on when they are due.
    private func loadNews(_ section: NewsSection, settings: NewsSettings,
                          now: Date = Date()) async -> (NewsList, downloadFailed: Bool) {
        Self.tidyCaches(settings: settings, now: now)
        var outcome = NewsLibrary.Outcome.notDue
        // Button taps reuse the cache, so the list doesn't change under the pointer. Reloads that macOS asks for in
        // between (other widgets, the widget starting again) find nothing due.
        if !PageStore.consumeReuseCache(for: section.id) || cachedNews(section, settings: settings, now: now).items.isEmpty {
            outcome = await library.refresh(
                settings.sources(for: section),
                // A minute early, in case the scheduled reload comes a little before its time.
                every: max(settings.refreshInterval.seconds - 60, Self.minimumFetchInterval),
                requestedAt: settings.refreshRequestedAt, now: now)
        }
        let news = cachedNews(section, settings: settings, now: now)
        PageStore.startOver(section.id, whenNewerThanShown: news.fetchedAt)
        return (news, outcome == .failed)
    }

    /// The category's stories from the sources that are turned on.
    private func cachedNews(_ section: NewsSection, settings: NewsSettings, now: Date = Date()) -> NewsList {
        library.list(from: settings.sources(for: section), including: section.includes, now: now)
    }

    /// Deletes what is too old to show, and what the settings say not to keep.
    static func tidyCaches(settings: NewsSettings, now: Date) {
        removeCacheOutsideAppGroup()
        NewsCache.shared.removeExpired(now: now)
        DigestStore.shared.removeExpired(now: now)
        ThumbnailStore.shared.removeExpired(now: now)
        if !settings.translatesStories {
            TranslationStore.shared.removeAll()
        }
        if settings.dimsReadStories {
            ReadStore.shared.removeExpired(now: now)
        } else {
            ReadStore.shared.removeAll()
        }
    }

    /// Before the App Group, the widget kept its cache in its own container; that copy is no longer read.
    private static func removeCacheOutsideAppGroup() {
        guard AppGroup.cacheDirectory != NewsCache.defaultDirectory else { return }
        NewsCache().removeAll()
    }

    /// The current page of the stories the settings let through, in the order they ask for, showing the translations in
    /// `translations`.
    private func makeEntry(_ news: NewsList, section: NewsSection, style: StyleOption, settings: NewsSettings,
                           translations: [String: String], family: WidgetFamily, date: Date) -> NewsEntry {
        let allItems = news.items
        let items = shownStories(news, settings: settings, translations: translations)
        let perPage = family.headlinesPerPage(style: style, look: settings.look)
        let pageCount = max(1, (items.count + perPage - 1) / perPage)
        let position = PageStore.position(for: section.id)
        // Wraps in both directions: position -1 is the last page.
        let page = (position % pageCount + pageCount) % pageCount
        let pageItems = Array(items.dropFirst(page * perPage).prefix(perPage))
        return NewsEntry(
            date: date,
            section: section,
            style: style,
            items: pageItems,
            ranks: section.showsRanks ? Self.ranks(of: pageItems, in: allItems) : [:],
            readIDs: settings.dimsReadStories ? ReadStore.shared.readIDs(of: pageItems) : [],
            fetchedAt: news.fetchedAt,
            position: position,
            page: page,
            pageCount: pageCount,
            look: settings.look,
            emptyReason: Self.emptyReason(of: news, section: section, settings: settings)
        )
    }

    /// The stories the settings let through, in the order they ask for, translated with `translations`. Muted words
    /// match the original and the translation.
    private func shownStories(_ news: NewsList, settings: NewsSettings, translations: [String: String]) -> [NewsItem] {
        settings.storyOrder.arrange(news.items, topStoryIDs: news.topStoryIDs)
            .map { $0.translated(using: translations) }
            .filter(settings.shows)
    }

    private static func emptyReason(of news: NewsList, section: NewsSection, settings: NewsSettings) -> EmptyReason {
        if case .topic = section, settings.topics.isEmpty { return .noTopics }
        if settings.sources(for: section).isEmpty { return .sourcesOff }
        if case .topic = section, news.items.isEmpty, news.fetchedAt != nil { return .nothingOnTopic }
        return .noNews
    }

    /// Each story's position in the whole list, starting at 1.
    private static func ranks(of items: [NewsItem], in allItems: [NewsItem]) -> [String: Int] {
        let ids = Set(items.map(\.id))
        var ranks: [String: Int] = [:]
        for (index, item) in allItems.enumerated() where ids.contains(item.id) {
            ranks[item.id] = index + 1
        }
        return ranks
    }

    /// The pictures of the rich style, downloading the ones not on disk yet.
    private func loadThumbnails(for entry: NewsEntry, family: WidgetFamily) async -> [String: Data] {
        guard entry.style == .rich else { return [:] }
        return await thumbnailStore.thumbnails(for: entry.items, leadItemIDs: Self.leadItemIDs(of: entry, family: family),
                                               leadMaxPixelSize: Self.leadMaxPixelSize(family: family))
    }

    // MARK: Translation

    /// Translations already made of the stories in `news`; none when translating is turned off.
    private func storedTranslations(of news: NewsList, settings: NewsSettings) -> [String: String] {
        guard settings.translatesStories else { return [:] }
        return StoryTranslation.storedTranslations(of: news.items)
    }

    /// Translates the stories without a translation, those on this page first and then the others in the order the
    /// pages show them, until `budget` runs out, and saves the new translations. After a download the stored ones of
    /// every story count as used, so they don't expire while the stories are cached. Returns the new translations and
    /// whether time ran out.
    private func translateStories(_ news: NewsList, pageItems: [NewsItem], settings: NewsSettings,
                                  stored: [String: String], budget: Duration,
                                  downloaded: Bool) async -> (translations: [String: String], ranOutOfTime: Bool) {
        guard settings.translatesStories else { return ([:], false) }
        let shown = pageItems + shownStories(news, settings: settings, translations: stored)
        let (translations, ranOutOfTime) = await WidgetTranslation.translate(shown, settings: settings, stored: stored, budget: budget)
        if !translations.isEmpty || downloaded {
            _ = try? TranslationStore.shared.save(translations, shownTexts: news.items.flatMap(\.translatableTexts))
        }
        return (translations, ranOutOfTime)
    }

    /// The picture of the lead story runs from edge to edge, which needs a sharper copy in all sizes but the small one.
    private static func leadItemIDs(of entry: NewsEntry, family: WidgetFamily) -> Set<String> {
        guard family != .systemSmall, let lead = entry.items.first else { return [] }
        return [lead.id]
    }

    private static func leadMaxPixelSize(family: WidgetFamily) -> Int {
        family == .systemExtraLarge ? CacheLimits.extraLargeLeadThumbnailMaxPixelSize : CacheLimits.leadThumbnailMaxPixelSize
    }
}

extension WidgetFamily {
    /// Stories that fit on one page of each widget size (see `ColorPage`, `MosaicPage` and `HeadlineList`).
    func headlinesPerPage(style: StyleOption, look: Look) -> Int {
        switch (style, self) {
        case (.rich, .systemLarge) where look == .mosaic: 3
        case (.rich, .systemSmall): 1
        case (.rich, .systemMedium): 2
        case (.rich, .systemLarge): 4
        case (.rich, .systemExtraLarge): 5
        case (.headlines, .systemSmall): 3
        case (.headlines, .systemMedium): 6
        case (.headlines, .systemLarge): 8
        case (.headlines, .systemExtraLarge): 16
        default: 5
        }
    }
}

/// Remembers the page position per category or topic (`NewsSection.id`), in the widget extension's own defaults.
/// Widgets of different sizes share it and each wraps it into its own page count.
enum PageStore {
    private static let defaults = UserDefaults.standard

    static func position(for sectionID: String) -> Int {
        defaults.integer(forKey: pageKey(sectionID))
    }

    /// Moves `pages` forward, or back when negative.
    static func turn(_ sectionID: String, by pages: Int) {
        defaults.set(position(for: sectionID) + pages, forKey: pageKey(sectionID))
        reuseCacheOnce(sectionID)
    }

    /// Makes the next reload show cached headlines instead of downloading, so a button
    /// tap never replaces the list (and resets the page) under the user's cursor.
    static func reuseCacheOnce(_ sectionID: String) {
        defaults.set(true, forKey: reuseKey(sectionID))
    }

    /// True once after `reuseCacheOnce`.
    static func consumeReuseCache(for sectionID: String) -> Bool {
        let reuse = defaults.bool(forKey: reuseKey(sectionID))
        if reuse {
            defaults.removeObject(forKey: reuseKey(sectionID))
        }
        return reuse
    }

    /// Back to the first page when newer headlines than the ones shown last have arrived, whoever downloaded them.
    static func startOver(_ sectionID: String, whenNewerThanShown fetchedAt: Date?) {
        guard let fetchedAt, defaults.object(forKey: shownKey(sectionID)) as? Date != fetchedAt else { return }
        defaults.set(fetchedAt, forKey: shownKey(sectionID))
        defaults.removeObject(forKey: pageKey(sectionID))
    }

    private static func pageKey(_ sectionID: String) -> String { "page.\(sectionID)" }
    private static func shownKey(_ sectionID: String) -> String { "shown.\(sectionID)" }
    private static func reuseKey(_ sectionID: String) -> String { "reuseCache.\(sectionID)" }
}

extension NewsEntry {
    /// Layout-only content for placeholders, the widget gallery and Xcode previews.
    /// The titles are clearly marked as samples; they are never shown as real news.
    static func sample(for section: NewsSection, style: StyleOption, family: WidgetFamily,
                       redacted: Bool = true, look: Look = NewsSettings.load().look) -> NewsEntry {
        let sources = section.sources
        let items = (0..<family.headlinesPerPage(style: style, look: look)).map { index in
            let source = sources[index % sources.count]
            let english = index.isMultiple(of: 2)
            return NewsItem(
                title: english
                    ? "Sample headline used to preview the widget layout"
                    : "示例标题：用于预览小组件排版效果的一条比较长的中文标题",
                url: URL(string: "https://example.com/\(index)")!,
                sourceID: source.id,
                date: Date(),
                detail: source.kind == .feed || source.kind == .wordpress ? nil : "+1,234★ · Swift",
                summary: english
                    ? "A sample summary that shows where the outlet's own description of the story goes."
                    : "示例摘要：这里显示媒体为这篇文章写的导语，最多两行。"
            )
        }
        return NewsEntry(
            date: Date(),
            section: section,
            style: style,
            items: items,
            ranks: section.showsRanks ? Dictionary(uniqueKeysWithValues: items.enumerated().map { ($1.id, $0 + 1) }) : [:],
            fetchedAt: Date(),
            position: 0,
            page: 0,
            pageCount: 3,
            look: look,
            isPlaceholder: redacted
        )
    }
}
