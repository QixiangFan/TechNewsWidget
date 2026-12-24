import Foundation
import NewsKit

/// The Daily Digest of today, which the widget and the window share: whichever needs it first picks it.
nonisolated enum TodaysDigest {
    /// Picked now if this is the first time it is needed today; nil while there is no news from today.
    static func current(settings: NewsSettings, now: Date = Date()) -> DailyDigest? {
        if let digest = DigestStore.shared.current(now: now) { return digest }
        let news = NewsLibrary.shared.list(from: settings.sources(for: .category(.all)), including: settings.shows, now: now)
        guard let fetchedAt = news.fetchedAt, fetchedAt >= DailyDigest.day(of: now).start else { return nil }
        return DigestStore.shared.current(pickingFrom: news, now: now)
    }

    /// The opened stories of `items`, which come from `digest`: those opened from it, and with dimming on also those
    /// opened elsewhere.
    static func readIDs(of items: [NewsItem], in digest: DailyDigest, settings: NewsSettings) -> Set<String> {
        digest.readIDs.union(settings.dimsReadStories ? ReadStore.shared.readIDs(of: items) : [])
    }
}
