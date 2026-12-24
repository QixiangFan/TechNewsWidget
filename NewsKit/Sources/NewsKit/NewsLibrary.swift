import Foundation
import os

/// The news of every source, shared by all widgets and the window: downloads what is due, keeps it in `NewsCache`
/// and puts the stories of a category together. Two widgets that show the same source download it once, also when
/// macOS reloads them at the same time.
public actor NewsLibrary {
    public enum Outcome: Sendable {
        /// Everything was recent enough.
        case notDue
        case downloaded
        /// The sources that were due didn't answer, though the Mac is online. They are asked again at `nextCheck`.
        case nothingNew
        /// Nothing could be reached, most likely because the Mac is offline. Nothing changed, so asking again soon retries.
        case failed
    }

    /// How one download ended.
    private enum Download {
        case succeeded
        /// The server answered with an error or with something unreadable.
        case refused
        /// No answer, which may be the source's fault or the network's.
        case unreachable
        /// The Mac has no network connection.
        case offline
    }

    /// The first time a source fails it is asked again this soon, then twice as long after every further failure, up
    /// to the refresh interval.
    static let firstRetryDelay: TimeInterval = 15 * 60
    /// A retry may come this much early, in case the scheduled reload does.
    static let retryTolerance: TimeInterval = 60

    private nonisolated let cache: NewsCache
    private nonisolated let service: NewsService
    /// The downloads running now, by source.
    private var downloads: [String: Task<Download, Never>] = [:]

    private static let logger = Logger(subsystem: "com.qixiangfan.TechNews", category: "NewsKit")

    public init(cache: NewsCache, service: NewsService = NewsService()) {
        self.cache = cache
        self.service = service
    }

    // MARK: Reading

    /// The cached stories of `sources` that `includes` accepts. Never uses the network.
    public nonisolated func list(from sources: [NewsSource], including includes: (NewsItem) -> Bool = { _ in true },
                                 now: Date = Date()) -> NewsList {
        NewsList(sources.map { ($0.id, cache.load($0.id, now: now)) }, including: includes, now: now)
    }

    /// Whether `refresh` would download something: a source was never asked, not for `interval`, or not since
    /// `requestedAt`. A source that failed is due sooner (see `firstRetryDelay`).
    public nonisolated func isDue(_ sources: [NewsSource], every interval: TimeInterval, requestedAt: Date? = nil,
                                  now: Date = Date()) -> Bool {
        sources.contains { source in
            guard let news = cache.load(source.id, now: now) else { return true }
            if let requestedAt, news.checkedAt < requestedAt { return true }
            let wait = min(interval, Self.retryDelay(after: news).map { $0 - Self.retryTolerance } ?? interval)
            return now.timeIntervalSince(news.checkedAt) >= wait
        }
    }

    /// When the first of the sources is due again; nil when one was never asked.
    public nonisolated func nextCheck(of sources: [NewsSource], every interval: TimeInterval, now: Date = Date()) -> Date? {
        let checks = sources.map { source in
            cache.load(source.id, now: now).map { news in
                news.checkedAt.addingTimeInterval(min(interval, Self.retryDelay(after: news) ?? interval))
            }
        }
        return checks.contains(nil) ? nil : checks.compactMap { $0 }.min()
    }

    /// How long to leave a failing source alone; nil when its last download succeeded.
    private static func retryDelay(after news: SourceNews) -> TimeInterval? {
        guard let failures = news.failures, failures > 0 else { return nil }
        return firstRetryDelay * pow(2, Double(min(failures, 10) - 1))
    }

    private nonisolated func isFailing(_ source: NewsSource, now: Date) -> Bool {
        (cache.load(source.id, now: now)?.failures ?? 0) > 0
    }

    // MARK: Downloading

    /// Downloads the sources again when one of them is due (see `isDue`). Those asked more than half an interval ago
    /// come along, so widgets that share sources end up refreshing together; a source that is only being retried
    /// brings no others. A source that fails keeps its stories.
    public func refresh(_ sources: [NewsSource], every interval: TimeInterval, requestedAt: Date? = nil,
                        now: Date = Date()) async -> Outcome {
        guard isDue(sources, every: interval, requestedAt: requestedAt, now: now) else { return .notDue }
        let isOnlyRetrying = !isDue(sources.filter { !isFailing($0, now: now) }, every: interval, requestedAt: requestedAt, now: now)
        let due = sources.filter { isDue([$0], every: isOnlyRetrying ? interval : interval / 2, requestedAt: requestedAt, now: now) }
        let earlier = due.map { cache.load($0.id, now: now) }
        // Started one after the other without waiting, so another call finds them in `downloads`.
        let running = due.map { downloads[$0.id] ?? startDownload(of: $0, now: now) }
        var results: [Download] = []
        for download in running {
            results.append(await download.value)
        }

        let hasSuccess = results.contains(.succeeded)
        if !hasSuccess, !results.contains(.refused) {
            // Sources that were fine until now don't all break at once.
            let wereFailing = earlier.allSatisfy { ($0?.failures ?? 0) > 0 }
            if results.contains(.offline) || !wereFailing { return .failed }
        }
        for (index, source) in due.enumerated() where results[index] != .succeeded {
            recordFailure(of: source, since: earlier[index], now: now)
        }
        return hasSuccess ? .downloaded : .nothingNew
    }

    /// Counts a failure once, also when several callers waited for the same download.
    private func recordFailure(of source: NewsSource, since earlier: SourceNews?, now: Date) {
        guard cache.load(source.id, now: now)?.checkedAt == earlier?.checkedAt else { return }
        _ = try? cache.save(SourceNews(checkedAt: now, fetchedAt: earlier?.fetchedAt, items: earlier?.items ?? [],
                                       failures: (earlier?.failures ?? 0) + 1, failingSince: earlier?.failingSince ?? now),
                            for: source.id)
    }

    private func startDownload(of source: NewsSource, now: Date) -> Task<Download, Never> {
        let task = Task {
            let result = await download(source, now: now)
            downloads[source.id] = nil
            return result
        }
        downloads[source.id] = task
        return task
    }

    /// Off the actor, so parsing one feed doesn't hold up the others. Not written inside the task above: Xcode 27's
    /// optimizer breaks tasks that return from a `do`/`catch` (see FetchTests).
    private nonisolated func download(_ source: NewsSource, now: Date) async -> Download {
        do {
            let items = try await service.fetchItems(from: source)
            try cache.save(SourceNews(checkedAt: now, fetchedAt: now, items: items), for: source.id)
            return .succeeded
        } catch {
            Self.logger.error("Fetching \(source.id, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            guard let error = error as? URLError else { return .refused }
            return error.code == .notConnectedToInternet ? .offline : .unreachable
        }
    }
}
