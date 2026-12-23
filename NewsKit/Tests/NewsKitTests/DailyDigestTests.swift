import Foundation
import Testing
@testable import NewsKit

@Suite struct DailyDigestTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func story(_ title: String, _ sourceID: String, hoursAgo: Double = 1) -> NewsItem {
        NewsItem(title: title, url: URL(string: "https://\(sourceID).example/\(title.utf8.map(String.init).joined())")!,
                 sourceID: sourceID, date: now.addingTimeInterval(-hoursAgo * 3600))
    }

    private func list(_ stories: [NewsItem]) -> NewsList {
        let bySource = Dictionary(grouping: stories, by: \.sourceID)
        return NewsList(NewsSource.all.map { source in
            (source.id, bySource[source.id].map { SourceNews(checkedAt: now, fetchedAt: now, items: $0) })
        }, including: { _ in true }, now: now)
    }

    private func store() -> DigestStore {
        DigestStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    @Test func aDayBeginsAtFive() {
        #expect(DailyDigest.day(of: date(23, 12), calendar: calendar) == DateInterval(start: date(23, 5), end: date(24, 5)))
        #expect(DailyDigest.day(of: date(23, 4, 59), calendar: calendar) == DateInterval(start: date(22, 5), end: date(23, 5)))
        #expect(DailyDigest.day(of: date(23, 5), calendar: calendar) == DateInterval(start: date(23, 5), end: date(24, 5)))
    }

    @Test func putsWhatSeveralOutletsReportFirst() {
        let news = list([
            story("小米新品发布", "ithome"), story("年度计划怎么写", "sspai"), story("爱范儿手表体验", "ifanr"),
            story("Zeppelin museum reopens", "verge"), story("Quantum startup Quibit raises money", "techcrunch"),
            story("SpaceX catches Starship again", "ars"), story("Starship caught by SpaceX", "hn"),
        ])
        let picked = DailyDigest.pick(from: news, start: now, now: now)
        #expect(picked.count == 5)
        #expect(["ars", "hn"].contains(picked[0].sourceID))
        // One slot per event, and one per source before any source gets a second.
        #expect(Set(picked.map(\.sourceID)).count == 5)
        #expect(picked.filter { $0.title.contains("Starship") }.count == 1)
    }

    @Test func leavesOutRoundupsRepositoriesAndOldNews() {
        let news = list([
            story("早报｜甲公司发布新品/乙公司裁员", "ifanr"), story("owner/repository", "github"),
            story("Yesteryear gadget retrospective", "verge", hoursAgo: 48), story("Fresh walrus discovery", "ars"),
        ])
        #expect(DailyDigest.pick(from: news, start: now, now: now).map(\.title) == ["Fresh walrus discovery"])
    }

    @Test func staysTheSameAllDayAndCountsWhatWasOpened() throws {
        let store = store()
        #expect(store.current(now: now) == nil)
        #expect(store.current(pickingFrom: list([]), now: now) == nil)
        let first = try #require(store.current(pickingFrom: list([story("Walrus discovery", "ars"), story("Zeppelin museum", "verge")]), now: now))
        #expect(first.items.count == 2)
        #expect(store.current(pickingFrom: list([story("Later news", "ars")]), now: now.addingTimeInterval(60)) == first)

        #expect(store.mark([first.items[1].id], asRead: true))
        #expect(!store.mark([first.items[1].id, "https://example.com/other"], asRead: true))
        #expect(store.current(now: now)?.readIDs == [first.items[1].id])
        #expect(store.mark([first.items[1].id], asRead: false))
        #expect(store.current(now: now)?.readIDs == [])

        let tomorrow = now.addingTimeInterval(86400)
        #expect(store.current(now: tomorrow) == nil)
        #expect(store.current(pickingFrom: list([story("Later news", "ars")]), now: tomorrow)?.items.map(\.title) == ["Later news"])
    }

    @Test func isDeletedAfterAFewDaysAndCountedInTheCache() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = DigestStore(directory: directory), cache = NewsCache(directory: directory)
        _ = store.current(pickingFrom: list([story("Walrus discovery", "ars")]), now: now)
        #expect(cache.usage().headlineBytes > 0)
        #expect(cache.usage().lastSaved == nil)
        store.removeExpired(now: now.addingTimeInterval(86400))
        #expect(cache.usage().headlineBytes > 0)
        store.removeExpired(now: now.addingTimeInterval(5 * 86400))
        #expect(cache.usage().headlineBytes == 0)
    }

    @Test func remembersTheOtherOutlets() throws {
        let store = store()
        let title = "Slate starts truck production in Indiana"
        let news = list([story(title, "ars"), story(title, "techcrunch")])
        let item = try #require(store.current(pickingFrom: news, now: now)?.items.first)
        #expect(item.otherReports?.count == 1)
        // Opening the story at the other outlet counts too.
        #expect(store.mark([item.allIDs[1]], asRead: true))
        #expect(store.current(now: now)?.readIDs == [item.id])
    }
}
