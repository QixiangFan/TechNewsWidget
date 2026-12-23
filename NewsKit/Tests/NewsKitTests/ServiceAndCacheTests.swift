import Foundation
import Testing
@testable import NewsKit

private func item(_ path: String, source: String = "s") -> NewsItem {
    NewsItem(title: path, url: URL(string: "https://example.com/\(path)")!, sourceID: source)
}

@Suite struct InterleaveTests {
    @Test func alternatesBetweenSourcesAndDropsDuplicates() {
        let first = [item("a1"), item("shared"), item("a3")]
        let second = [item("b1"), item("shared"), item("b3"), item("b4")]
        let merged = NewsList.interleave([first, second], limit: 100)
        #expect(merged.map(\.title) == ["a1", "b1", "shared", "a3", "b3", "b4"])
    }

    @Test func stopsAtLimit() {
        let list = (0..<10).map { item("i\($0)") }
        #expect(NewsList.interleave([list], limit: 4).count == 4)
    }
}

private final class RequestCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var counts: [String: Int] = [:]

    func add(_ host: String) { lock.withLock { counts[host, default: 0] += 1 } }
    func reset(_ host: String) { lock.withLock { counts[host] = 0 } }
    func count(_ host: String) -> Int { lock.withLock { counts[host] ?? 0 } }
}

/// Answers requests to the hosts in `feeds` without the network, with a feed of two stories. Each host answers
/// after its own delay, so the sources finish in a different order than they started.
private final class StubFeeds: URLProtocol {
    static let feeds: [String: (status: Int, delay: Double)] = [
        "a.example": (200, 0.15), "b.example": (200, 0.05), "c.example": (200, 0.1), "broken.example": (500, 0),
        // Its first story links to a local file.
        "local.example": (200, 0), "shared.example": (200, 0.1),
    ]
    static let requests = RequestCounter()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url, let host = url.host, let feed = Self.feeds[host] else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
            return
        }
        Self.requests.add(host)
        let firstLink = host == "local.example" ? "file:///etc/hosts" : "https://\(host)/1"
        let body = """
            <rss version="2.0"><channel><title>\(host)</title>
            <item><title>\(host) one</title><link>\(firstLink)</link></item>
            <item><title>\(host) two</title><link>https://\(host)/2</link></item>
            </channel></rss>
            """
        DispatchQueue.global().asyncAfter(deadline: .now() + feed.delay) { [self] in
            let response = HTTPURLResponse(url: url, statusCode: feed.status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }
}

private func temporaryDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("NewsKitTests-\(UUID().uuidString)", isDirectory: true)
}

@Suite struct FetchTests {
    private let cache = NewsCache(directory: temporaryDirectory())
    private let library: NewsLibrary
    private let start = Date(timeIntervalSince1970: 1_790_000_000)

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubFeeds.self]
        library = NewsLibrary(cache: cache, service: NewsService(session: URLSession(configuration: configuration)))
    }

    private func sources(_ ids: [String]) -> [NewsSource] {
        ids.map { NewsSource(id: $0, name: $0, category: .english, url: "https://\($0).example/feed") }
    }

    // scripts/package.sh also runs this optimized: Xcode 27's optimizer once broke the task group that did this,
    // so it stopped waiting after the first source answered and the release app crashed.
    @Test func waitsForEverySourceAndReportsFailures() async {
        let sources = sources(["a", "b", "c", "broken"])
        #expect(await library.refresh(sources, every: 3600, now: start) == .downloaded)
        let list = library.list(from: sources, now: start)
        #expect(list.items.map(\.sourceID) == ["a", "b", "c", "a", "b", "c"])
        #expect(list.failedSourceIDs == ["broken"])
        #expect(list.fetchedAt == start)
    }

    @Test func leavesOutStoriesThatDontLinkToTheWeb() async {
        _ = await library.refresh(sources(["local"]), every: 3600, now: start)
        #expect(library.list(from: sources(["local"]), now: start).items.map(\.url.absoluteString) == ["https://local.example/2"])
    }

    @Test func downloadsASourceOnceForEveryCategoryThatShowsIt() async throws {
        #expect(await library.refresh(sources(["a", "b"]), every: 3600, now: start) == .downloaded)
        #expect(await library.refresh(sources(["b"]), every: 3600, now: start.addingTimeInterval(60)) == .notDue)
        // "c" is new, so it is downloaded, but "b" is recent enough to stay.
        #expect(await library.refresh(sources(["b", "c"]), every: 3600, now: start.addingTimeInterval(60)) == .downloaded)
        #expect(cache.load("b", now: start)?.fetchedAt == start)
        // Once "a" and "b" are due, "c" comes along and all are in step.
        let later = start.addingTimeInterval(3600)
        #expect(await library.refresh(sources(["a", "b", "c"]), every: 3600, now: later) == .downloaded)
        #expect(library.oldestCheck(of: sources(["a", "b", "c"]), now: later) == later)
    }

    @Test func sharesDownloadsThatRunAtTheSameTime() async {
        StubFeeds.requests.reset("shared.example")
        async let first = library.refresh(sources(["shared"]), every: 3600, now: start)
        async let second = library.refresh(sources(["shared"]), every: 3600, now: start)
        #expect(await [first, second] == [.downloaded, .downloaded])
        #expect(StubFeeds.requests.count("shared.example") == 1)
    }

    @Test func keepsTheStoriesOfASourceThatStopsAnswering() async throws {
        try cache.save(SourceNews(checkedAt: start, fetchedAt: start, items: [item("old", source: "broken")]), for: "broken")
        let later = start.addingTimeInterval(7200)
        #expect(await library.refresh(sources(["a", "broken"]), every: 3600, now: later) == .downloaded)
        let list = library.list(from: sources(["broken"]), now: later)
        #expect(list.items.map(\.title) == ["old"])
        #expect(list.failedSourceIDs == ["broken"])
        // It isn't asked again before the others are.
        #expect(!library.isDue(sources(["broken"]), every: 3600, now: later.addingTimeInterval(60)))
        #expect(library.list(from: sources(["broken"]), now: start.addingTimeInterval(CacheLimits.maxAge)).items.isEmpty)
    }

    @Test func staysDueWhenEverythingFails() async {
        #expect(await library.refresh(sources(["broken"]), every: 3600, now: start) == .failed)
        #expect(library.isDue(sources(["broken"]), every: 3600, now: start))
    }

    @Test func downloadsAgainWhenAsked() async {
        _ = await library.refresh(sources(["a"]), every: 3600, now: start)
        let request = start.addingTimeInterval(10)
        #expect(library.isDue(sources(["a"]), every: 3600, requestedAt: request, now: request))
        #expect(await library.refresh(sources(["a"]), every: 3600, requestedAt: request, now: request) == .downloaded)
        #expect(!library.isDue(sources(["a"]), every: 3600, requestedAt: request, now: request))
    }
}

/// Answers `https://bytes.example/<count>` with that many bytes, announcing the length only when the
/// query is `announced`, as a chunked download from a real server wouldn't.
private final class StubBytes: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let url = request.url!
        let count = Int(url.lastPathComponent)!
        let headers = url.query == "announced" ? ["Content-Length": "\(count)"] : [:]
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(count: count))
        client?.urlProtocolDidFinishLoading(self)
    }
}

@Suite struct DownloadLimitTests {
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubBytes.self]
        return URLSession(configuration: configuration)
    }()

    @Test func readsResponsesUpToTheLimit() async throws {
        let (data, _) = try await session.data(from: URL(string: "https://bytes.example/1000")!, maxBytes: 1000)
        #expect(data.count == 1000)
    }

    @Test(arguments: ["https://bytes.example/1001", "https://bytes.example/1001?announced"])
    func stopsBeyondTheLimit(_ address: String) async {
        let error = await #expect(throws: URLError.self) {
            try await session.data(from: URL(string: address)!, maxBytes: 1000)
        }
        #expect(error?.code == .dataLengthExceedsMaximum)
    }
}

@Suite struct NewsCacheTests {
    private let directory = temporaryDirectory()
    private var cache: NewsCache { NewsCache(directory: directory) }
    private let start = Date(timeIntervalSince1970: 1_790_000_000)

    private func news(_ items: [NewsItem], at date: Date) -> SourceNews {
        SourceNews(checkedAt: date, fetchedAt: date, items: items)
    }

    @Test func roundTripsAndExpires() throws {
        try cache.save(news([item("x")], at: start), for: "verge")
        #expect(cache.load("verge", now: start.addingTimeInterval(60))?.items.map(\.title) == ["x"])
        #expect(cache.load("ars", now: start) == nil)
        #expect(cache.load("verge", now: start.addingTimeInterval(CacheLimits.maxAge)) == nil)
    }

    @Test func removesExpiredUnreadableAndOldFilesOnly() throws {
        try cache.save(news([item("fresh")], at: start), for: "verge")
        try cache.save(news([item("old")], at: start.addingTimeInterval(-CacheLimits.maxAge)), for: "github")
        try Data("not json".utf8).write(to: directory.appendingPathComponent("source-hn.json"))
        // Version 1.0's file for a category.
        try Data("{}".utf8).write(to: directory.appendingPathComponent("news-all.json"))
        try Data("keep".utf8).write(to: directory.appendingPathComponent("unrelated.json"))

        #expect(cache.removeExpired(now: start) == 3)
        let remaining = try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
        #expect(remaining == ["source-verge.json", "unrelated.json"])
    }

    @Test func measuresAndClearsHeadlinesAndThumbnails() throws {
        #expect(cache.usage() == CacheUsage())

        let written = try cache.save(news([item("x")], at: Date()), for: "verge")
        let thumbs = directory.appendingPathComponent("thumbs", isDirectory: true)
        try FileManager.default.createDirectory(at: thumbs, withIntermediateDirectories: true)
        try Data(count: 1_000).write(to: thumbs.appendingPathComponent("a.jpg"))
        try Data(count: 500).write(to: thumbs.appendingPathComponent("b-640.jpg"))

        let usage = cache.usage()
        #expect(usage.headlineBytes == written)
        #expect(usage.thumbnailBytes == 1_500)
        #expect(usage.thumbnailCount == 2)
        #expect(usage.totalBytes == written + 1_500)
        #expect(usage.lastSaved != nil)

        #expect(cache.removeAll())
        #expect(cache.usage() == CacheUsage())
        #expect(cache.load("verge") == nil)
    }

    @Test func trimsItemsUntilFileFitsHardCap() throws {
        // Very long URLs push 30 items well past the cap.
        let longPath = String(repeating: "p", count: 2_000)
        let items = (0..<CacheLimits.maxItemsPerSource).map { item("\(longPath)\($0)") }
        #expect(try NewsCache.encode(news(items, at: start)).count <= CacheLimits.maxFileBytes)
    }
}
