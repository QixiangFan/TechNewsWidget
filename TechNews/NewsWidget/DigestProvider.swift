import Foundation
import NewsKit
import WidgetKit

struct DigestEntry: TimelineEntry {
    let date: Date
    /// The day's stories, all of them on one page.
    let news: NewsEntry

    var readCount: Int { news.items.filter { news.readIDs.contains($0.id) }.count }
    var isFinished: Bool { !news.items.isEmpty && readCount == news.items.count }
}

/// Supplies the Daily Digest widget: five stories picked when the first news of the day arrives (see `DailyDigest`)
/// and kept until the next morning, so it downloads news once a day at most. Uses the same news, pictures and
/// translations as `NewsProvider`.
struct DigestProvider: TimelineProvider {
    private let library = NewsLibrary.shared
    private let store = DigestStore.shared
    private let thumbnailStore = ThumbnailStore.shared

    func placeholder(in context: Context) -> DigestEntry {
        .sample()
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (DigestEntry) -> Void) {
        let isPreview = context.isPreview, family = context.family
        Task {
            let settings = NewsSettings.load()
            // The widget gallery needs an instant answer: today's digest if there is one, or a redacted sample.
            if isPreview {
                guard let digest = store.current() else { return completion(.sample()) }
                var news = makeNews(digest, settings: settings, translations: storedTranslations(digest, settings: settings), date: Date())
                news.thumbnails = thumbnailStore.cachedThumbnails(for: news.items, leadItemIDs: [])
                completion(DigestEntry(date: Date(), news: news))
            } else {
                completion(await loadEntry(settings: settings, family: family, now: Date(), translationBudget: .seconds(3)).entry)
            }
        }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<DigestEntry>) -> Void) {
        let family = context.family
        Task {
            let now = Date()
            let (entry, isMissing, translationsLeft) = await loadEntry(
                settings: .load(), family: family, now: now, translationBudget: NewsProvider.translationBudget)
            var nextRefresh = DailyDigest.day(of: now).end
            if isMissing {
                nextRefresh = min(nextRefresh, now.addingTimeInterval(NewsProvider.retryInterval))
            }
            if translationsLeft {
                nextRefresh = min(nextRefresh, now.addingTimeInterval(NewsProvider.translationRetryInterval))
            }
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }

    /// Today's digest with its pictures and translations. `isMissing` is true when no news of today could be downloaded.
    private func loadEntry(settings: NewsSettings, family: WidgetFamily, now: Date,
                           translationBudget: Duration) async -> (entry: DigestEntry, isMissing: Bool, translationsLeft: Bool) {
        NewsProvider.tidyCaches(settings: settings, now: now)
        guard let digest = await loadDigest(settings: settings, now: now) else {
            var news = NewsEntry(date: now, section: .category(.all), style: .rich, items: [], fetchedAt: nil, position: 0,
                                 page: 0, pageCount: 1)
            news.emptyReason = settings.sources(for: .category(.all)).isEmpty ? .sourcesOff : .noNews
            return (DigestEntry(date: now, news: news), true, false)
        }
        let stored = storedTranslations(digest, settings: settings)
        var news = makeNews(digest, settings: settings, translations: stored, date: now)
        let items = news.items
        // The medium size shows no pictures.
        async let thumbnails = family == .systemMedium ? [:] : thumbnailStore.thumbnails(for: items, leadItemIDs: [])
        let (translations, ranOutOfTime) = await WidgetTranslation.translate(
            items, settings: settings, stored: stored, budget: translationBudget)
        if !translations.isEmpty {
            _ = try? TranslationStore.shared.save(translations, shownTexts: digest.items.flatMap(\.translatableTexts))
        }
        let pictures = await thumbnails
        news.items = items.map { $0.translated(using: translations) }
        news.thumbnails = pictures
        return (DigestEntry(date: now, news: news), false, ranOutOfTime)
    }

    /// Today's digest, picked now if this is the first time it is needed today and there is news from today.
    private func loadDigest(settings: NewsSettings, now: Date) async -> DailyDigest? {
        if let digest = store.current(now: now) { return digest }
        let sources = settings.sources(for: .category(.all))
        let dayStart = DailyDigest.day(of: now).start
        _ = await library.refresh(sources, every: settings.refreshInterval.seconds, requestedAt: dayStart, now: now)
        let news = library.list(from: sources, including: settings.shows, now: now)
        guard let fetchedAt = news.fetchedAt, fetchedAt >= dayStart else { return nil }
        return store.current(pickingFrom: news, now: now)
    }

    /// The digest's stories, without those that the settings hide since it was picked. A story counts as read when it
    /// was opened here, in another widget or in the window.
    private func makeNews(_ digest: DailyDigest, settings: NewsSettings, translations: [String: String], date: Date) -> NewsEntry {
        let items = digest.items.map { $0.translated(using: translations) }.filter(settings.shows)
        return NewsEntry(
            date: date, section: .category(.all), style: .rich, items: items,
            readIDs: digest.readIDs.union(settings.dimsReadStories ? ReadStore.shared.readIDs(of: items) : []),
            fetchedAt: digest.start, position: 0, page: 0, pageCount: 1)
    }

    private func storedTranslations(_ digest: DailyDigest, settings: NewsSettings) -> [String: String] {
        settings.translatesStories ? StoryTranslation.storedTranslations(of: digest.items) : [:]
    }
}

extension DigestEntry {
    /// Layout-only content for the widget gallery and previews, with the first `readCount` stories read.
    static func sample(readCount: Int = 0, redacted: Bool = true) -> DigestEntry {
        var news = NewsEntry.sample(for: .category(.all), style: .headlines, family: .systemMedium, redacted: redacted)
        news.items = Array(news.items.prefix(DailyDigest.storyCount))
        news.readIDs = Set(news.items.prefix(readCount).map(\.id))
        return DigestEntry(date: Date(), news: news)
    }
}
