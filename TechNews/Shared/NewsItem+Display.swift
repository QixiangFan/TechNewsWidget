import NewsKit
import SwiftUI

// Presentation helpers shared by the app and the widget.

extension NewsItem {
    /// What the item's picture shows, which decides how it is framed.
    enum Artwork {
        /// A news photo, cropped to fill.
        case photo
        /// A GitHub owner's avatar, shown whole in a circle.
        case avatar
        /// No picture: the story is set as text.
        case text
    }

    var artwork: Artwork {
        guard imageURL != nil else { return .text }
        return source?.kind == .githubTrending ? .avatar : .photo
    }

    /// The original title under a translated one; nil when the title isn't translated (a GitHub repository
    /// name keeps its title while its description is translated).
    var originalTitle: String? {
        guard let original, original.title != title else { return nil }
        return original.title
    }

    /// "also in TechCrunch" or "also in 2 outlets", for a story that other outlets report too.
    var otherReportsLabel: LocalizedStringResource? {
        guard let otherReports, let first = otherReports.first else { return nil }
        return otherReports.count == 1
            ? "also in \(SourceStyle.name(for: first.sourceID))"
            : "also in \(otherReports.count) outlets"
    }

    /// Repository names are code.
    var titleDesign: Font.Design {
        source?.kind == .githubTrending ? .monospaced : .default
    }
}

extension Date {
    /// "18:08" for today, "Sep 28" / "9月28日" for earlier days. Always correct, unlike
    /// "2 hours ago", which would go stale between widget refreshes.
    func newsTimestamp(now: Date = .now) -> String {
        if Calendar.current.isDate(self, inSameDayAs: now) {
            return formatted(date: .omitted, time: .shortened)
        }
        return formatted(.dateTime.month(.abbreviated).day())
    }
}
