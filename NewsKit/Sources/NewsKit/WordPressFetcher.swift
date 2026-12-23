import Foundation

/// Parses the WordPress REST API (`/wp-json/wp/v2/posts`). Unlike the site's RSS feed it includes
/// each post's featured image. If the API fails, `NewsService` falls back to `feedURL(for:)`.
enum WordPressFetcher {
    private struct Post: Decodable {
        struct Rendered: Decodable {
            let rendered: String
        }

        let link: String
        let title: Rendered
        let excerpt: Rendered?
        /// "2026-09-29T17:45:51": UTC, but without a zone designator.
        let date_gmt: String?
        /// Empty when the post has no featured image.
        let jetpack_featured_media_url: String?
        /// Only where the source's address asks for it, for sites without Jetpack (量子位).
        let _embedded: Embedded?

        var imageAddress: String? {
            jetpack_featured_media_url?.nonEmpty ?? _embedded?.featuredImage
        }
    }

    /// The featured image that `_embed=wp:featuredmedia` puts into a post. Decoding never fails, so an odd or
    /// missing picture doesn't cost the story: WordPress sends an error object for a deleted picture and may send
    /// an empty array where there are no sizes.
    private struct Embedded: Decodable {
        let featuredImage: String?

        /// Wide enough for the window's lead story; the original can be several megabytes.
        private static let preferredWidth = 1000

        private struct Media: Decodable {
            struct Details: Decodable {
                let sizes: [String: Size]
            }

            struct Size: Decodable {
                let width: Int
                let source_url: String
            }

            let source_url: String
            let details: Details?

            enum CodingKeys: String, CodingKey {
                case source_url
                case details = "media_details"
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                source_url = try container.decode(String.self, forKey: .source_url)
                details = try? container.decode(Details.self, forKey: .details)
            }
        }

        private enum CodingKeys: String, CodingKey {
            case media = "wp:featuredmedia"
        }

        init(from decoder: Decoder) throws {
            let media = (try? decoder.container(keyedBy: CodingKeys.self).decode([Media].self, forKey: .media))?.first
            let smallestWideEnough = media?.details?.sizes.values
                .filter { $0.width >= Self.preferredWidth }
                .min { $0.width < $1.width }
            featuredImage = smallestWideEnough?.source_url ?? media?.source_url
        }
    }

    static func parse(_ data: Data, source: NewsSource) throws -> [NewsItem] {
        try JSONDecoder().decode([Post].self, from: data).compactMap { post in
            guard !post.title.rendered.isEmpty, let url = URL(string: post.link) else { return nil }
            return NewsItem(
                title: post.title.rendered,
                url: url,
                sourceID: source.id,
                date: post.date_gmt.flatMap { FeedDate.parse($0 + "Z") },
                summary: post.excerpt?.rendered,
                imageURL: post.imageAddress.flatMap { FeedImage.url(from: $0, relativeTo: url) }
            )
        }
    }

    /// The site's standard RSS feed, e.g. https://techcrunch.com/feed/ for the TechCrunch API.
    static func feedURL(for apiURL: URL) -> URL {
        var components = URLComponents()
        components.scheme = apiURL.scheme
        components.host = apiURL.host
        components.path = "/feed/"
        return components.url ?? apiURL
    }
}
