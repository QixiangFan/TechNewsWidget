import Foundation
import Testing
@testable import NewsKit

@Suite struct SavedStoreTests {
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("NewsKitTests-\(UUID().uuidString)", isDirectory: true)
    private var store: SavedStore { SavedStore(directory: directory) }

    private func item(_ name: String) -> NewsItem {
        NewsItem(title: name, url: URL(string: "https://example.com/\(name)")!, sourceID: "verge",
                 date: Date(timeIntervalSince1970: 1_790_000_000), summary: "About \(name) and more",
                 imageURL: URL(string: "https://img.example/\(name).jpg"),
                 discussionURL: URL(string: "https://news.ycombinator.com/item?id=\(name)"))
    }

    @Test func keepsTheLastSavedFirstAndEachOnce() throws {
        #expect(try store.items().isEmpty)
        try store.add(item("a"))
        try store.add(item("b"))
        #expect(try store.add(item("a")).map(\.title) == ["b", "a"])
        #expect(try store.items() == [item("b"), item("a")])
        #expect(try store.remove(item("b")) == [item("a")])
        #expect(try store.items() == [item("a")])
        try store.remove(item("a"))
        #expect(try store.items().isEmpty)
    }

    @Test func savesTheOriginalOfATranslatedStory() throws {
        try store.add(item("a").translated(using: ["a": "甲"]))
        #expect(try store.items() == [item("a")])
    }

    @Test func recognizesAStorySavedAtAnotherOutlet() throws {
        var merged = item("a")
        merged.otherReports = [.init(sourceID: "ars", url: item("b").url)]
        try store.add(merged)
        #expect(try store.add(item("b")).count == 1)
        #expect(try store.remove(item("b")).isEmpty)
    }

    @Test func refusesMoreThanTheLimitInsteadOfDroppingStories() throws {
        let items = (0..<CacheLimits.maxSavedStories).map { item("\($0)") }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(items).write(to: directory.appendingPathComponent(SavedStore.fileName))
        #expect(throws: SavedStore.Failure.full) { try store.add(item("more")) }
        #expect(try store.items() == items)
    }

    @Test func leavesAnUnreadableFileAlone() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent(SavedStore.fileName)
        try Data("not json".utf8).write(to: file)
        #expect(throws: (any Error).self) { try store.add(item("a")) }
        #expect(try Data(contentsOf: file) == Data("not json".utf8))
    }

    @Test func survivesClearingTheCache() throws {
        // Like the App Group's container.
        let cache = NewsCache(directory: directory.appendingPathComponent("Library/Caches/TechNews"))
        let store = SavedStore(directory: directory.appendingPathComponent("Library/Application Support/TechNews"))
        try cache.save(SourceNews(checkedAt: Date(), fetchedAt: Date(), items: [item("a")]), for: "verge")
        try store.add(item("a"))
        #expect(cache.removeAll())
        #expect(cache.load("verge") == nil)
        #expect(try store.items().count == 1)
    }
}
