import NewsKit
import SwiftUI

/// What the window can show: today's digest, the stories saved for later, a category or one of the user's topics.
enum WindowPage: Hashable, Identifiable {
    case digest
    case saved
    case section(NewsSection)

    var id: String {
        switch self {
        case .digest: "digest"
        case .saved: "saved"
        case let .section(section): section.id
        }
    }

    /// Where the page's stories come from. The digest is picked from everything, and stories are saved from anywhere.
    var section: NewsSection {
        switch self {
        case .digest, .saved: .category(.all)
        case let .section(section): section
        }
    }

    var title: Text {
        switch self {
        case .digest: Text("Daily Digest")
        case .saved: Text("Read Later")
        case let .section(section): section.title
        }
    }

    /// For the row of tabs, where every point counts.
    var shortTitle: Text {
        switch self {
        case .digest, .saved: title
        case let .section(section): section == .category(.github) ? section.shortTitle : section.title
        }
    }

    var symbolName: String {
        switch self {
        case .digest: "sun.max"
        case .saved: "bookmark"
        case let .section(section): section.outlineSymbolName
        }
    }

    var tone: PhotoTone {
        switch self {
        case .digest: .morning
        case .saved: .bookshelf
        case let .section(section): section.tone
        }
    }

    /// ⌘0 for the digest, ⌘L for the saved stories and ⌘1–⌘9 for the others in the order `pages` lists them.
    func shortcut(among pages: [WindowPage]) -> KeyboardShortcut? {
        if self == .saved { return KeyboardShortcut("l", modifiers: .command) }
        guard let index = pages.filter({ $0 != .saved }).firstIndex(of: self), index < 10 else { return nil }
        return KeyboardShortcut(KeyEquivalent(Character("\(index)")), modifiers: .command)
    }
}

/// A story of the page, translated.
struct Card: Identifiable {
    let item: NewsItem
    /// Hacker News only.
    var rank: Int?
    var showsSource = true
    var isRead = false
    /// Marked with a bookmark. Not on the page of saved stories, where all of them are.
    var isSaved = false

    var id: String { item.id }
}

/// Everything `ColorWindow` and `MosaicWindow` draw.
struct WindowModel {
    enum Content {
        case loading
        case nothing(PageMessage)
        case stories([Card])
    }

    let pages: [WindowPage]
    let page: WindowPage
    @Binding var selection: String
    let content: Content
    /// "2/5" next to the digest and the number of saved stories and of each topic's, by page.
    let counts: [String: String]
    let news: NewsList?

    /// The story that gets the most room, the first one with a photo, and the others in order.
    static func lead(of cards: [Card]) -> (lead: Card, rest: [Card])? {
        guard let first = cards.first else { return nil }
        let lead = first.rank == nil ? cards.first { $0.item.artwork == .photo } ?? first : first
        return (lead, cards.filter { $0.id != lead.id })
    }
}

/// Why a page has no stories, and what to do about it.
enum PageMessage {
    case noNews
    case nothingOnTopic(NewsTopic)
    case nothingSaved
    case allMuted
}

struct PageMessageView: View {
    let message: PageMessage
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        switch message {
        case .noNews:
            ContentUnavailableView {
                Label("No headlines right now", systemImage: "wifi.exclamationmark")
            } description: {
                Text("Check your network connection, then press Refresh.")
            }
        case let .nothingOnTopic(topic):
            ContentUnavailableView {
                Label("Nothing about \(topic.name) right now", systemImage: topic.symbolName)
            } description: {
                Text("Stories appear here as soon as a title mentions one of the topic's words.")
            } actions: {
                Button("Edit Topics…") {
                    SettingsTab.open(.topics, with: openSettings)
                }
            }
        case .nothingSaved:
            ContentUnavailableView {
                Label("Nothing saved yet", systemImage: "bookmark")
            } description: {
                Text("Right-click a story and choose Save for Later. It stays here until you remove it.")
            }
        case .allMuted:
            ContentUnavailableView {
                Label("Every story here is muted", systemImage: "eye.slash")
            } description: {
                Text("Each of these headlines mentions one of your muted words.")
            } actions: {
                Button("Edit Muted Words…") {
                    SettingsTab.open(.content, with: openSettings)
                }
            }
        }
    }
}

/// When the page was downloaded, which sources didn't answer, and a link to a newer release.
struct StatusLine: View {
    let news: NewsList?
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let release = UpdateChecker.shared.newerRelease {
            Button {
                openURL(release.page)
            } label: {
                Label("Version \(release.version) is available · Download", systemImage: "arrow.down.circle.fill")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.tint)
            .linkPointer()
        }
        if let news {
            if !news.failedSourceIDs.isEmpty {
                let names = news.failedSourceIDs.map { SourceStyle.name(for: $0) }
                Label("Couldn't reach \(names.formatted(.list(type: .and)))", systemImage: "exclamationmark.triangle")
            }
            if let fetchedAt = news.fetchedAt {
                Text("Updated \(fetchedAt.formatted(date: .omitted, time: .shortened))")
            }
        }
    }
}

struct RefreshButton: View {
    let isLoading: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Refresh", systemImage: "arrow.clockwise")
                .spinning(isLoading)
        }
        .keyboardShortcut("r")
        .disabled(isLoading)
    }
}

extension View {
    /// Spins the refresh arrow while loading (macOS 15 and later; earlier versions pulse it).
    @ViewBuilder
    func spinning(_ isActive: Bool) -> some View {
        if #available(macOS 15.0, *) {
            symbolEffect(.rotate, isActive: isActive)
        } else {
            symbolEffect(.pulse, isActive: isActive)
        }
    }
}
