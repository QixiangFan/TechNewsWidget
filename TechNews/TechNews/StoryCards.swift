import AppKit
import NewsKit
import SwiftUI

// What both looks build their stories from.

/// Opens the article in the default browser and marks it read (see `ReadingHistory`). The context menu also marks it
/// read or unread, saves it for later, and copies or shares the link. The label is told whether the pointer is over it. The number of
/// comments in a `StoryByline` opens the discussion instead.
struct StoryButton<Label: View>: View {
    let card: Card
    @ViewBuilder let label: (_ isHovered: Bool) -> Label

    @Environment(\.openURL) private var openURL
    @State private var isHovered = false

    var body: some View {
        Button {
            ReadingHistory.shared.markRead(card.item)
            openURL(card.item.url)
        } label: {
            label(isHovered)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .linkPointer()
        .readAccessibilityValue(card.isRead)
        // On top of the card's button, because a button inside another one's label gets no clicks.
        .overlayPreferenceValue(CommentsAnchor.self) { anchor in
            if let anchor, let discussion = card.item.discussion {
                GeometryReader { proxy in
                    CommentsButton(item: card.item, discussion: discussion, frame: proxy[anchor])
                }
            }
        }
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.25), value: isHovered)
        .contextMenu { StoryMenu(item: card.item) }
    }
}

/// Where a `StoryByline` shows the number of comments.
private struct CommentsAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Makes the number of comments at `frame` a link of its own, underlined under the pointer.
private struct CommentsButton: View {
    let item: NewsItem
    let discussion: URL
    let frame: CGRect

    @Environment(\.openURL) private var openURL
    @State private var isHovered = false

    var body: some View {
        Button {
            ReadingHistory.shared.markRead(item)
            openURL(discussion)
        } label: {
            Color.clear
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(.secondary)
                        .frame(height: 1)
                        .padding(.horizontal, 5)
                        .padding(.bottom, 4)
                        .opacity(isHovered ? 1 : 0)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .linkPointer()
        .onHover { isHovered = $0 }
        .help("Open Comments on Hacker News")
        .accessibilityLabel(Text("Open Comments on Hacker News"))
        // A little larger than the text, which is small.
        .frame(width: frame.width + 10, height: frame.height + 10)
        .position(x: frame.midX, y: frame.midY)
    }
}

/// The story's photo, filling its frame. It grows a little under the pointer and fades once the story was opened.
struct StoryPhoto: View {
    let card: Card
    /// How many pixels wide to ask for.
    let width: Int
    var isHovered = false

    var body: some View {
        RemoteImage(url: card.item.photoURL(width: width)) {
            Rectangle().fill(.primary.opacity(0.06))
        }
        .scaleEffect(isHovered ? 1.03 : 1)
        .clipped()
        .compositingGroup()
        .opacity(card.isRead ? ReadStyle.fadedOpacity : 1)
        .accessibilityHidden(true)
    }
}

extension NewsItem {
    func photoURL(width: Int) -> URL? {
        imageURL.map { ThumbnailStore.downloadURL(for: $0, width: width) }
    }
}

/// A GitHub owner's picture.
struct Avatar: View {
    let card: Card
    let size: CGFloat

    var body: some View {
        RemoteImage(url: card.item.imageURL) { Circle().fill(.primary.opacity(0.08)) }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .opacity(card.isRead ? ReadStyle.fadedOpacity : 1)
            .accessibilityHidden(true)
    }
}

/// A story's position on the Hacker News front page.
struct RankNumber: View {
    let rank: Int
    let size: CGFloat

    var body: some View {
        Text(rank, format: .number)
            .font(.system(size: size, weight: .light).monospacedDigit())
            .lineLimit(1)
            .foregroundStyle(.tertiary)
    }
}

/// The title, with the original title under a translation.
struct StoryTitle: View {
    let card: Card
    let size: CGFloat
    var weight = Font.Weight.semibold
    var lineLimit = 3

    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.25) {
            Text(card.item.title)
                .font(.system(size: size, weight: weight, design: card.item.titleDesign))
                .tracking(size > 24 ? -0.4 : 0)
                .lineSpacing(size * 0.14)
                .lineLimit(lineLimit)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(ReadStyle.title(card.isRead))
            if let originalTitle = card.item.originalTitle {
                Text(originalTitle)
                    .font(.system(size: max(11.5, size * 0.42)))
                    .lineLimit(size > 24 ? 2 : 1)
                    .foregroundStyle(ReadStyle.summary(card.isRead))
            }
        }
        .multilineTextAlignment(.leading)
    }
}

/// "TechCrunch  2 hours ago  also in The Verge", or the story's stats where the page has a single outlet.
struct StoryByline: View {
    let card: Card
    var size: CGFloat = 11.5

    var body: some View {
        // Where else it ran is left out rather than cut short.
        ViewThatFits(in: .horizontal) {
            if let otherReports = card.item.otherReportsLabel {
                line(otherReports: otherReports)
            }
            line(otherReports: nil)
        }
        .font(.system(size: size))
        .lineLimit(1)
        .foregroundStyle(.secondary)
    }

    /// "mubi.com · ▲680 · " and "💬352", for a story whose comments are on another page than the story.
    private var statsAndComments: (stats: String, comments: String)? {
        guard card.item.discussionURL != nil, let detail = card.item.detail,
              let start = detail.range(of: "💬", options: .backwards)?.lowerBound else { return nil }
        return (String(detail[..<start]), String(detail[start...]))
    }

    private func line(otherReports: LocalizedStringResource?) -> some View {
        HStack(spacing: size * 0.6) {
            if card.showsSource {
                Text(SourceStyle.name(for: card.item.sourceID))
                    .fontWeight(.semibold)
            }
            if let (stats, comments) = statsAndComments {
                HStack(spacing: 0) {
                    Text(verbatim: stats)
                    Text(verbatim: comments)
                        .anchorPreference(key: CommentsAnchor.self, value: .bounds) { $0 }
                }
            } else if let detail = card.item.detail {
                Text(detail)
            } else if let date = card.item.date {
                Text(date, format: .relative(presentation: .named))
            }
            if let otherReports {
                Text(otherReports)
            }
            if card.isSaved {
                Image(systemName: "bookmark.fill")
                    .font(.system(size: size * 0.85))
                    .accessibilityLabel(Text("Read Later"))
            }
        }
    }
}

struct StoryMenu: View {
    let item: NewsItem
    @Environment(\.openURL) private var openURL
    @AppStorage(NewsSettings.Key.dimsReadStories, store: AppGroup.defaults) private var dimsReadStories = true

    var body: some View {
        Button("Open in Browser", systemImage: "safari") {
            ReadingHistory.shared.markRead(item)
            openURL(item.url)
        }
        ForEach(item.otherReports ?? [], id: \.url) { report in
            Button("Open at \(SourceStyle.name(for: report.sourceID))", systemImage: "arrow.up.right.square") {
                ReadingHistory.shared.markRead(item)
                openURL(report.url)
            }
        }
        if let discussion = item.discussion {
            Button("Open Comments on Hacker News", systemImage: "bubble.left.and.bubble.right") {
                ReadingHistory.shared.markRead(item)
                openURL(discussion)
            }
        }
        if SavedStories.shared.contains(item) {
            Button("Remove from Read Later", systemImage: "bookmark.slash") {
                SavedStories.shared.remove(item)
            }
        } else if SavedStories.shared.isFull {
            Button("Read Later is full", systemImage: "bookmark") {}
                .disabled(true)
        } else {
            Button("Save for Later", systemImage: "bookmark") {
                SavedStories.shared.add(item)
            }
        }
        if dimsReadStories {
            if ReadingHistory.shared.isRead(item) {
                Button("Mark as Unread", systemImage: "circle") {
                    ReadingHistory.shared.markUnread(item)
                }
            } else {
                Button("Mark as Read", systemImage: "checkmark.circle") {
                    ReadingHistory.shared.markRead(item)
                }
            }
        }
        Button("Copy Link", systemImage: "link") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(item.url.absoluteString, forType: .string)
        }
        ShareLink(item: item.url)
    }
}

/// Stories dim slightly while pressed.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

extension View {
    /// The pointing-hand cursor over clickable cards (macOS 15 and later).
    @ViewBuilder
    func linkPointer() -> some View {
        if #available(macOS 15.0, *) {
            pointerStyle(.link)
        } else {
            self
        }
    }
}
