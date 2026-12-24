import Foundation

/// Parses the Algolia Hacker News search API (one request returns the whole front page).
enum HackerNewsFetcher {
    private struct Response: Decodable {
        let hits: [Hit]
    }

    private struct Hit: Decodable {
        let objectID: String
        let title: String?
        let url: String?
        /// Body of "Ask HN" / "Show HN" text posts, in HTML.
        let story_text: String?
        let points: Int?
        let num_comments: Int?
        let created_at_i: TimeInterval?
    }

    static func parse(_ data: Data, source: NewsSource) throws -> [NewsItem] {
        let response = try JSONDecoder().decode(Response.self, from: data)
        return response.hits.compactMap { hit in
            // "Ask HN" / "Show HN" text posts have no external URL; link to the discussion instead.
            let externalURL = hit.url.flatMap(URL.init(string:)).flatMap { $0.isWebAddress ? $0 : nil }
            guard let title = hit.title,
                  let discussion = URL(string: "https://news.ycombinator.com/item?id=\(hit.objectID)") else {
                return nil
            }
            let domain = externalURL?.host.map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 }
            let stats = "▲\(hit.points ?? 0) · 💬\(hit.num_comments ?? 0)"
            return NewsItem(
                title: title,
                url: externalURL ?? discussion,
                sourceID: source.id,
                date: hit.created_at_i.map(Date.init(timeIntervalSince1970:)),
                detail: [domain, stats].compactMap { $0 }.joined(separator: " · "),
                summary: hit.story_text.flatMap { isOnlyLinks($0) ? nil : $0 },
                discussionURL: externalURL == nil ? nil : discussion
            )
        }
    }

    /// Some posts say nothing but where else to look.
    private static func isOnlyLinks(_ html: String) -> Bool {
        html.replacingOccurrences(of: "<p>", with: " ").plainText().split(separator: " ").allSatisfy { $0.contains("://") }
    }
}
