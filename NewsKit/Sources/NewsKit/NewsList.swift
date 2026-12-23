import Foundation

/// The stories of a category, put together from the cached news of its sources (see `NewsLibrary`).
public struct NewsList: Equatable, Sendable {
    /// Interleaved by source, with a story that several outlets report shown once
    /// (`NewsItem.otherReports`), at most `CacheLimits.maxItemsPerCategory`.
    public let items: [NewsItem]
    /// The most important stories (see `TopStories`), all of them in `items`, most important first.
    public let topStoryIDs: [String]
    /// The sources that didn't answer when they were last asked. Their earlier stories are still in `items`.
    public let failedSourceIDs: [String]
    /// When the newest of the sources' news was downloaded; nil when there is none yet.
    public let fetchedAt: Date?

    /// `news` holds each source's cached news in the order the sources take turns; `includes` picks the stories
    /// that belong in the category.
    init(_ news: [(sourceID: String, news: SourceNews?)], including includes: (NewsItem) -> Bool, now: Date) {
        let reports = news.map { ($0.news?.items ?? []).filter(includes) }
        let (lists, standIns) = TopStories.merged(reports)
        // Picked from every report, so a story far down one feed still counts as coverage, then looked up among
        // the ones that are kept.
        let kept = Dictionary(lists.joined().map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var topStories: [NewsItem] = []
        for story in TopStories.pick(from: reports, now: now) {
            guard let item = kept[standIns[story.id] ?? story.id], !topStories.contains(item) else { continue }
            topStories.append(item)
        }
        items = Self.interleave(lists, limit: CacheLimits.maxItemsPerCategory, keeping: topStories)
        topStoryIDs = topStories.map(\.id)
        failedSourceIDs = news.filter { entry in
            entry.news.map { $0.fetchedAt == nil || $0.fetchedAt! < $0.checkedAt } ?? false
        }.map(\.sourceID)
        fetchedAt = news.compactMap(\.news?.fetchedAt).max()
    }

    /// Round-robin merge so every source shows up near the top, dropping duplicate URLs.
    static func interleave(_ lists: [[NewsItem]], limit: Int) -> [NewsItem] {
        var merged: [NewsItem] = []
        var seen = Set<URL>()
        let longest = lists.map(\.count).max() ?? 0
        for index in 0..<longest {
            for list in lists where index < list.count {
                let item = list[index]
                if seen.insert(item.url).inserted {
                    merged.append(item)
                    if merged.count == limit { return merged }
                }
            }
        }
        return merged
    }

    /// `interleave`, but `required` stories that fell past the limit replace the last ones.
    static func interleave(_ lists: [[NewsItem]], limit: Int, keeping required: [NewsItem]) -> [NewsItem] {
        var merged = interleave(lists, limit: limit)
        let mergedIDs = Set(merged.map(\.id))
        let requiredIDs = Set(required.map(\.id))
        let missing = required.filter { !mergedIDs.contains($0.id) }
        while merged.count + missing.count > limit,
              let index = merged.lastIndex(where: { !requiredIDs.contains($0.id) }) {
            merged.remove(at: index)
        }
        return merged + missing
    }
}
