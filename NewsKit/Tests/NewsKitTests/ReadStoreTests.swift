import Foundation
import Testing
@testable import NewsKit

@Suite struct ReadStoreTests {
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("NewsKitTests-\(UUID().uuidString)", isDirectory: true)
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private var store: ReadStore { ReadStore(directory: directory) }

    @Test func remembersOpenedStoriesWithoutTheirAddresses() throws {
        store.markRead(["https://example.com/a", "https://example.com/b"], now: start)
        #expect(store.readIDs(among: ["https://example.com/a", "https://example.com/b", "https://example.com/c"], now: start)
            == ["https://example.com/a", "https://example.com/b"])
        let saved = try String(contentsOf: directory.appendingPathComponent("read.json"), encoding: .utf8)
        #expect(!saved.contains("example.com"))
    }

    @Test func forgetsStoriesAfterThreeDays() throws {
        store.markRead(["old"], now: start)
        store.markRead(["new"], now: start.addingTimeInterval(2 * 24 * 3600))
        let later = start.addingTimeInterval(CacheLimits.maxAge + 60)
        #expect(store.readIDs(among: ["old", "new"], now: later) == ["new"])

        store.removeExpired(now: later.addingTimeInterval(2 * 24 * 3600))
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("read.json").path))
    }

    @Test func opensAgainAndMarksUnread() {
        store.markRead(["a", "b"], now: start)
        // Opening it again restarts its three days.
        store.markRead(["a"], now: start.addingTimeInterval(2 * 24 * 3600))
        #expect(store.readIDs(among: ["a", "b"], now: start.addingTimeInterval(CacheLimits.maxAge + 60)) == ["a"])
        store.markUnread(["a"], now: start)
        #expect(store.readIDs(among: ["a", "b"], now: start) == ["b"])
    }

    @Test func staysUnderItsCapByDroppingTheStoriesOpenedFirst() {
        for index in 0..<600 {
            store.markRead(["story \(index)"], now: start.addingTimeInterval(Double(index)))
        }
        let usage = NewsCache(directory: directory).usage()
        #expect(usage.readBytes > 0 && usage.readBytes <= CacheLimits.maxReadBytes)
        let now = start.addingTimeInterval(600)
        #expect(store.readIDs(among: (590..<600).map { "story \($0)" }, now: now).count == 10)
        #expect(store.readIDs(among: ["story 0"], now: now).isEmpty)
    }

    @Test func removesItsFileAndCountsTowardsTheCacheUsage() throws {
        store.markRead(["a"], now: start)
        let bytes = try FileManager.default.attributesOfItem(atPath: directory.appendingPathComponent("read.json").path)[.size] as? Int
        let usage = NewsCache(directory: directory).usage()
        #expect(usage.readBytes == bytes)
        #expect(usage.totalBytes == bytes)

        #expect(store.removeAll())
        #expect(store.readIDs(among: ["a"], now: start).isEmpty)
        #expect(store.removeAll())
    }
}
