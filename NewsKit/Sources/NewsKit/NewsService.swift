import Foundation
import os

public enum NewsError: Error, LocalizedError {
    case badStatus(String, Int)
    case unreadableFeed(String, String)

    public var errorDescription: String? {
        switch self {
        case let .badStatus(sourceID, code): "\(sourceID): HTTP \(code)"
        case let .unreadableFeed(sourceID, reason): "\(sourceID): \(reason)"
        }
    }
}

/// Downloads the stories of a source. `NewsLibrary` decides when, and keeps them.
public struct NewsService: Sendable {
    static let logger = Logger(subsystem: "com.qixiangfan.TechNews", category: "NewsKit")

    private let session: URLSession

    public init(session: URLSession = .newsKit) {
        self.session = session
    }

    /// Fetches a single source, capped at `CacheLimits.maxItemsPerSource`. Stories whose link isn't a web address are left out.
    public func fetchItems(from source: NewsSource) async throws -> [NewsItem] {
        let items: [NewsItem]
        switch source.kind {
        case .feed:
            items = try FeedParser.parse(try await data(from: source.url, sourceID: source.id), source: source)
        case .wordpress:
            let posts = try? WordPressFetcher.parse(try await data(from: source.url, sourceID: source.id), source: source)
            if let posts, !posts.isEmpty {
                items = posts
            } else {
                Self.logger.notice("WordPress API of \(source.id, privacy: .public) unavailable, using its RSS feed")
                let feed = try await data(from: WordPressFetcher.feedURL(for: source.url), sourceID: source.id)
                items = try FeedParser.parse(feed, source: source)
            }
        case .hackerNews:
            items = try HackerNewsFetcher.parse(try await data(from: source.url, sourceID: source.id), source: source)
        case .githubTrending:
            let page = try? await data(from: source.url, sourceID: source.id)
            let trending = page.map { GitHubTrendingFetcher.parseTrendingPage($0, source: source) } ?? []
            if trending.isEmpty {
                Self.logger.notice("GitHub trending page unavailable, using search API")
                let fallback = try await data(from: GitHubTrendingFetcher.searchURL(), sourceID: source.id)
                items = try GitHubTrendingFetcher.parseSearchResponse(fallback, source: source)
            } else {
                items = trending
            }
        }
        return Array(items.filter(\.url.isWebAddress).prefix(CacheLimits.maxItemsPerSource))
    }

    private func data(from url: URL, sourceID: String) async throws -> Data {
        let (data, response) = try await session.data(from: url, maxBytes: CacheLimits.maxDownloadBytes)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw NewsError.badStatus(sourceID, http.statusCode)
        }
        return data
    }
}

extension URLSession {
    /// Of the app or the widget; command-line tools have none.
    private static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    /// Session used for all fetching. It is ephemeral and has no URLCache, so raw
    /// feed / HTML responses are never written to disk; only the small `NewsCache` is.
    public static let newsKit: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForRequest = 8
        configuration.timeoutIntervalForResource = 15
        configuration.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) TechNews/\(version)",
        ]
        return URLSession(configuration: configuration)
    }()

    /// `data(from:)` that stops with `URLError.dataLengthExceedsMaximum` as soon as the response says or turns
    /// out to be larger than `maxBytes`, instead of holding all of it in memory first.
    func data(from url: URL, maxBytes: Int) async throws -> (Data, URLResponse) {
        let (bytes, response) = try await bytes(from: url)
        guard response.expectedContentLength <= maxBytes else { throw URLError(.dataLengthExceedsMaximum) }
        var data = Data(capacity: Int(max(response.expectedContentLength, 0)))
        for try await byte in bytes {
            guard data.count < maxBytes else { throw URLError(.dataLengthExceedsMaximum) }
            data.append(byte)
        }
        return (data, response)
    }
}
