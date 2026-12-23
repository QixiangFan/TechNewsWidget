import NewsKit
import SwiftUI

// Shared by the app and the widget (the Shared folder belongs to both targets).

extension NewsCategory {
    /// Name shown in the app's category picker and the widget header.
    var localizedTitle: LocalizedStringResource {
        switch self {
        case .all: "All"
        case .ai: "AI"
        case .chinese: "Chinese Media"
        case .english: "English Media"
        case .hackerNews: "Hacker News"
        case .github: "GitHub Trending"
        }
    }

    /// Shorter name for tight spots such as the small widget's header.
    var shortTitle: LocalizedStringResource {
        switch self {
        case .all: "All"
        case .ai: "AI"
        case .chinese: "Chinese"
        case .english: "English"
        case .hackerNews: "Hacker News"
        case .github: "GitHub"
        }
    }

    /// SF Symbol shown next to the category name.
    var symbolName: String {
        switch self {
        case .all: "newspaper.fill"
        case .ai: "sparkles"
        case .chinese: "globe.asia.australia.fill"
        case .english: "globe.americas.fill"
        case .hackerNews: "flame.fill"
        case .github: "chevron.left.forwardslash.chevron.right"
        }
    }

    /// Tints the category's symbol, the selected tab and the widget's background wash.
    var accentColor: Color {
        switch self {
        case .all: .indigo
        case .ai: .blue
        case .chinese: .red
        case .english: .purple
        case .hackerNews: .orange
        case .github: .indigo
        }
    }
}

extension NewsTopic {
    /// Colors the built-in categories don't use.
    static let palette: [Color] = [.teal, .pink, .green, .brown, .cyan]

    var accentColor: Color { Self.palette[abs(color) % Self.palette.count] }
    var symbolName: String { symbol ?? "number" }
}

extension NewsSection {
    /// Name shown in the app's tabs and the widget header. A topic has the name the user gave it.
    var title: Text {
        switch self {
        case let .category(category): Text(category.localizedTitle)
        case let .topic(topic): Text(verbatim: topic.name)
        }
    }

    /// Shorter name for tight spots such as the small widget's header.
    var shortTitle: Text {
        switch self {
        case let .category(category): Text(category.shortTitle)
        case let .topic(topic): Text(verbatim: topic.name)
        }
    }

    var symbolName: String {
        switch self {
        case let .category(category): category.symbolName
        case let .topic(topic): topic.symbolName
        }
    }

    var accentColor: Color {
        switch self {
        case let .category(category): category.accentColor
        case let .topic(topic): topic.accentColor
        }
    }

    /// Hacker News is a ranking and has no pictures, so its stories show their position instead.
    var showsRanks: Bool {
        self == .category(.hackerNews)
    }

    /// True when headlines come from several outlets, so each row should name its source.
    var mixesSources: Bool {
        sources.count > 1
    }
}
