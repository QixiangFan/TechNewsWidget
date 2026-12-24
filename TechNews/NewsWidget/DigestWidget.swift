import AppIntents
import NewsKit
import SwiftUI
import WidgetKit

/// "Daily Digest": the five stories of the day, and a sign that you are done with them.
struct DigestWidget: Widget {
    static let kind = "DigestWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: DigestProvider()) { entry in
            DigestWidgetView(entry: entry)
        }
        .configurationDisplayName("Daily Digest")
        .description("The five most important stories of the day, picked every morning.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct DigestWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    let entry: DigestEntry

    var body: some View {
        let context = WidgetContext(family: family, isFullColor: renderingMode == .fullColor && showsBackground)
        DigestContent(entry: entry, context: context)
            .containerBackground(for: .widget) {
                DigestBackdrop(entry: entry, context: context)
            }
    }
}

extension DigestEntry {
    /// The small size shows one story at a time: the first that wasn't opened yet.
    var nextStory: NewsEntry {
        var next = news
        next.items = Array(news.items.filter { !news.readIDs.contains($0.id) }.prefix(1))
        return next
    }

    /// What the widget draws in `context`.
    func shownNews(in context: WidgetContext) -> NewsEntry {
        var shown = context.isSmall ? nextStory : news
        // Everything but the pages of stories is drawn on the plain field or panels.
        if !showsStoryPage(in: context) { shown.thumbnails = [:] }
        return shown
    }

    /// The pages of stories look like the other widget's. The medium size lists the titles, and once every story was
    /// opened there is a message instead.
    func showsStoryPage(in context: WidgetContext) -> Bool {
        !news.items.isEmpty && !isFinished && context.family != .systemMedium
    }
}

/// Header and stories. The small size goes through the stories one by one, the others list them all.
struct DigestContent: View {
    let entry: DigestEntry
    let context: WidgetContext

    var body: some View {
        let news = entry.shownNews(in: context)
        if entry.showsStoryPage(in: context) {
            WidgetFrame(entry: news, context: context, position: context.isSmall ? entry.readCount : 0) {
                if WidgetLayout(entry: news, context: context).showsHeaderInFooter {
                    DigestCount(entry: entry)
                        .frame(height: 20)
                } else {
                    DigestHeader(entry: entry, context: context)
                }
            } page: {
                switch news.look {
                case .color: ColorPage(stories: news.stories, entry: news, context: context)
                case .mosaic: MosaicPage(stories: news.stories, entry: news, context: context, symbolName: "sun.max")
                }
            }
        } else if news.look == .mosaic, context.family == .systemMedium, !news.items.isEmpty {
            mosaicList
        } else {
            VStack(alignment: .leading, spacing: 10) {
                DigestHeader(entry: entry, context: context)
                if entry.news.items.isEmpty {
                    EmptyStateView(isSmall: context.isSmall, reason: entry.news.emptyReason)
                    Spacer(minLength: 0)
                } else {
                    listOrMessage
                }
            }
            .padding(WidgetLayout.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .onDarkSurface(context.isFullColor)
            .digestTransitions(of: entry)
        }
    }

    @ViewBuilder
    private var listOrMessage: some View {
        switch context.family {
        case .systemMedium where !entry.isFinished:
            lines
        case .systemLarge:
            // The stories stay within reach under the message.
            FinishedView(layout: .stacked)
            lines
        default:
            FinishedView(layout: context.isSmall ? .stacked : .row)
        }
    }

    /// The count large on a dark panel, next to the titles.
    private var mosaicList: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Image(systemName: "sun.max")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                    .widgetAccentable()
                Spacer(minLength: 0)
                Text(verbatim: "\(entry.readCount)/\(entry.news.items.count)")
                    .font(.system(size: 30, weight: .light).monospacedDigit())
                    .contentTransition(.numericText(value: Double(entry.readCount)))
                    .accessibilityLabel(Text("\(entry.readCount) of \(entry.news.items.count) read"))
                Text("Daily Digest")
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(14)
            .frame(width: 96, alignment: .leading)
            .frame(maxHeight: .infinity)
            .onDarkSurface(context.isFullColor)
            .background { if context.isFullColor { MosaicFill(surface: .block) } }
            Group {
                if entry.isFinished {
                    FinishedView(layout: .row)
                } else {
                    lines
                }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .digestTransitions(of: entry)
    }

    /// One line per story, five of which fill the medium size's 106 pt.
    private var lines: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(entry.news.stories.enumerated()), id: \.element.id) { index, story in
                DigestLine(story: story, number: index + 1, section: entry.news.section)
            }
        }
        .invalidatableContent()
    }
}

private extension View {
    func digestTransitions(of entry: DigestEntry) -> some View {
        animation(.smooth(duration: 0.55), value: entry.readCount)
            .redacted(reason: entry.news.isPlaceholder ? .placeholder : [])
    }
}

/// The widget's name, and a segment for each story, filled once it was opened.
private struct DigestHeader: View {
    let entry: DigestEntry
    let context: WidgetContext

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "sun.max")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .widgetAccentable()
            Text("Daily Digest")
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
            if !context.isSmall {
                Text(entry.date, format: .dateTime.month(.abbreviated).day())
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if !entry.news.items.isEmpty {
                if !context.isSmall { segments }
                DigestCount(entry: entry)
            }
        }
        // As tall as the page buttons in the other widget's header, so the stories start at the same height.
        .frame(height: 20)
    }

    private var segments: some View {
        HStack(spacing: 2.5) {
            ForEach(0..<entry.news.items.count, id: \.self) { index in
                Capsule()
                    .fill(index < entry.readCount ? AnyShapeStyle(.primary) : AnyShapeStyle(.primary.opacity(0.25)))
                    .frame(width: 11, height: 3)
                    .widgetAccentable(index < entry.readCount)
            }
        }
        .accessibilityHidden(true)
    }
}

/// "2/5"
private struct DigestCount: View {
    let entry: DigestEntry

    var body: some View {
        Text(verbatim: "\(entry.readCount)/\(entry.news.items.count)")
            .font(.system(size: 10, weight: .semibold).monospacedDigit())
            .foregroundStyle(.secondary)
            .contentTransition(.numericText(value: Double(entry.readCount)))
            .accessibilityLabel(Text("\(entry.readCount) of \(entry.news.items.count) read"))
    }
}

/// "1  Title  The Verge" on one line; the number becomes a check mark once the story was opened.
private struct DigestLine: View {
    let story: Story
    let number: Int
    let section: NewsSection

    var body: some View {
        StoryButton(story: story, section: section) {
            HStack(spacing: 8) {
                Group {
                    if story.isRead {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8.5, weight: .bold))
                    } else {
                        Text(number, format: .number)
                            .font(.system(size: 11).monospacedDigit())
                    }
                }
                .foregroundStyle(.secondary)
                .frame(width: 10, height: 14)
                Text(story.item.title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(ReadStyle.title(story.isRead))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(SourceStyle.name(for: story.item.sourceID))
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                    .layoutPriority(1)
            }
            .lineLimit(1)
            .frame(height: 14)
        }
    }
}

/// Every story of the day was opened.
private struct FinishedView: View {
    enum Layout { case stacked, row }
    let layout: Layout

    var body: some View {
        let stack = layout == .stacked
            ? AnyLayout(VStackLayout(spacing: 9)) : AnyLayout(HStackLayout(spacing: 13))
        stack {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 32, weight: .light))
                .widgetAccentable()
            VStack(alignment: layout == .stacked ? .center : .leading, spacing: 3) {
                Text("All done for today")
                    .font(.system(size: 14, weight: .semibold))
                Text("New stories tomorrow morning")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(layout == .stacked ? .center : .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .transition(.scale(scale: 0.9).combined(with: .opacity))
    }
}

/// The lead story's photo and its color, like the other widget, or the color of early light.
struct DigestBackdrop: View {
    let entry: DigestEntry
    let context: WidgetContext

    var body: some View {
        let news = entry.shownNews(in: context)
        if news.look == .mosaic, !entry.showsStoryPage(in: context) {
            // The medium size's titles are on a light panel, messages on a dark one.
            MosaicFill(surface: context.family == .systemMedium && !news.items.isEmpty ? .tile : .block)
        } else {
            // Four rows leave the large size's photo less room than the other widget's three.
            WidgetBackdrop(entry: news, context: context, fallbackTone: .morning, largePhotoHeight: 116)
        }
    }
}

#Preview("Small", as: .systemSmall) {
    DigestWidget()
} timeline: {
    DigestEntry.sample(redacted: false)
    DigestEntry.sample(readCount: 5, redacted: false)
}

#Preview("Medium", as: .systemMedium) {
    DigestWidget()
} timeline: {
    DigestEntry.sample(readCount: 2, redacted: false)
    DigestEntry.sample(readCount: 5, redacted: false)
}

#Preview("Large", as: .systemLarge) {
    DigestWidget()
} timeline: {
    DigestEntry.sample(readCount: 2, redacted: false)
    DigestEntry.sample(readCount: 5, redacted: false)
}
