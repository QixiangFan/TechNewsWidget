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
        /// Every download failed, most likely because the Mac is offline. Nothing changed, so asking again soon retries.
        case failed
    }

    private nonisolated let cache: NewsCache
    private nonisolated let service: NewsService
    /// The downloads running now, by source; true when one succeeded.
    private var downloads: [String: Task<Bool, Never>] = [:]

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

    /// Whether `refresh` would download something: a source was never asked, not for `interval`, or not since `requestedAt`.
    public nonisolated func isDue(_ sources: [NewsSource], every interval: TimeInterval, requestedAt: Date? = nil,
                                  now: Date = Date()) -> Bool {
        sources.contains { source in
            guard let checkedAt = cache.load(source.id, now: now)?.checkedAt else { return true }
            if let requestedAt, checkedAt < requestedAt { return true }
            return now.timeIntervalSince(checkedAt) >= interval
        }
    }

    /// When the source that was asked longest ago was asked; nil when one never was.
    public nonisolated func oldestCheck(of sources: [NewsSource], now: Date = Date()) -> Date? {
        let checks = sources.map { cache.load($0.id, now: now)?.checkedAt }
        return checks.contains(nil) ? nil : checks.compactMap { $0 }.min()
    }

    // MARK: Downloading

    /// Downloads the sources again when one of them is due (see `isDue`). Those asked more than half an interval ago
    /// come along, so widgets that share sources end up refreshing together. A source that fails keeps its stories
    /// and waits for the next interval, unless they all fail.
    public func refresh(_ sources: [NewsSource], every interval: TimeInterval, requestedAt: Date? = nil,
                        now: Date = Date()) async -> Outcome {
        guard isDue(sources, every: interval, requestedAt: requestedAt, now: now) else { return .notDue }
        // Started one after the other without waiting, so another call finds them in `downloads`.
        let running = sources.filter { isDue([$0], every: interval / 2, requestedAt: requestedAt, now: now) }
            .map { source in (source, downloads[source.id] ?? startDownload(of: source, now: now)) }
        var failed: [NewsSource] = []
        for (source, download) in running where await !download.value {
            failed.append(source)
        }
        guard failed.count < running.count else { return .failed }
        for source in failed {
            let earlier = cache.load(source.id, now: now)
            _ = try? cache.save(SourceNews(checkedAt: now, fetchedAt: earlier?.fetchedAt, items: earlier?.items ?? []),
                                for: source.id)
        }
        return .downloaded
    }

    private func startDownload(of source: NewsSource, now: Date) -> Task<Bool, Never> {
        let task = Task {
            let succeeded = await download(source, now: now)
            downloads[source.id] = nil
            return succeeded
        }
        downloads[source.id] = task
        return task
    }

    /// Off the actor, so parsing one feed doesn't hold up the others. Not written inside the task above: Xcode 27's
    /// optimizer breaks tasks that return from a `do`/`catch` (see FetchTests).
    private nonisolated func download(_ source: NewsSource, now: Date) async -> Bool {
        do {
            let items = try await service.fetchItems(from: source)
            try cache.save(SourceNews(checkedAt: now, fetchedAt: now, items: items), for: source.id)
            return true
        } catch {
            Self.logger.error("Fetching \(source.id, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
