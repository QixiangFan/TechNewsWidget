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
    static let accentColor = Color.orange

    /// The small size shows one story at a time: the first that wasn't opened yet.
    var nextStory: NewsEntry {
        var next = news
        next.items = Array(news.items.filter { !news.readIDs.contains($0.id) }.prefix(1))
        return next
    }
}

/// Header and stories. The small size goes through the stories one by one, the others list them all.
struct DigestContent: View {
    let entry: DigestEntry
    let context: WidgetContext

    var body: some View {
        let onPhoto = context.isSmall && entry.nextStory.heroPhoto(in: context) != nil
        VStack(alignment: .leading, spacing: context.isSmall ? 8 : 10) {
            DigestHeader(entry: entry, context: context, onPhoto: onPhoto)
            if entry.news.items.isEmpty {
                EmptyStateView(isSmall: context.isSmall, reason: entry.news.emptyReason)
                Spacer(minLength: 0)
            } else {
                stories
                    .invalidatableContent()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(WidgetContent.margin)
        .animation(.smooth(duration: 0.55), value: entry.readCount)
        .redacted(reason: entry.news.isPlaceholder ? .placeholder : [])
    }

    @ViewBuilder
    private var stories: some View {
        switch context.family {
        case .systemSmall:
            if let item = entry.nextStory.items.first {
                SmallStory(story: Story(item: item, rank: nil), entry: entry.nextStory, context: context)
                    .id(item.id)
                    .transition(.push(from: .trailing))
            } else {
                FinishedView(layout: .stacked)
            }
        case .systemLarge:
            if entry.isFinished {
                // The stories stay within reach under the message.
                FinishedView(layout: .stacked)
                    .frame(maxHeight: .infinity)
                Hairline()
                lines
            } else {
                // Five rows of 49 pt fill the 286 pt under the header.
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(entry.news.items) { item in
                        RichRow(story: Story(item: item, rank: nil, isRead: entry.news.readIDs.contains(item.id)), entry: entry.news,
                                artworkSize: CGSize(width: 65, height: 49), titleSize: 11.5)
                    }
                }
            }
        default:
            if entry.isFinished {
                FinishedView(layout: .row)
            } else {
                lines
            }
        }
    }

    /// One line per story, five of which fill the medium size's 106 pt.
    private var lines: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(entry.news.items.enumerated()), id: \.element.id) { index, item in
                DigestLine(item: item, number: index + 1, isRead: entry.news.readIDs.contains(item.id), section: entry.news.section)
            }
        }
    }
}

/// The widget's name, and a segment for each story, filled once it was opened.
private struct DigestHeader: View {
    let entry: DigestEntry
    let context: WidgetContext
    let onPhoto: Bool

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "sun.max.fill")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(onPhoto ? .white : DigestEntry.accentColor)
                .widgetAccentable()
            Text("Daily Digest")
                .font(.system(size: 11, weight: .bold))
                .lineLimit(1)
            if !context.isSmall {
                Text(entry.date, format: .dateTime.month(.abbreviated).day())
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
            if !entry.news.items.isEmpty {
                progress
            }
        }
        // As tall as the page buttons in the other widget's header, so the stories start at the same height.
        .frame(height: 20)
        .foregroundStyle(onPhoto ? .white : .primary)
        .shadow(color: onPhoto ? .black.opacity(0.35) : .clear, radius: 3, y: 1)
    }

    private var progress: some View {
        let count = entry.news.items.count
        return HStack(spacing: 5) {
            if !context.isSmall {
                HStack(spacing: 2.5) {
                    ForEach(0..<count, id: \.self) { index in
                        Capsule()
                            .fill(index < entry.readCount ? AnyShapeStyle(DigestEntry.accentColor) : AnyShapeStyle(.quaternary))
                            .frame(width: 11, height: 4)
                            .widgetAccentable(index < entry.readCount)
                    }
                }
            }
            Text(verbatim: "\(entry.readCount)/\(count)")
                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                .foregroundStyle(onPhoto ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                .contentTransition(.numericText(value: Double(entry.readCount)))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(entry.readCount) of \(count) read"))
    }
}

/// "1  Title  The Verge" on one line; the number becomes a check mark once the story was opened.
private struct DigestLine: View {
    let item: NewsItem
    let number: Int
    let isRead: Bool
    let section: NewsSection

    var body: some View {
        Button(intent: OpenArticleIntent(url: item.url, section: section)) {
            HStack(spacing: 7) {
                Image(systemName: isRead ? "checkmark.circle.fill" : "\(number).circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(isRead ? AnyShapeStyle(.tertiary) : AnyShapeStyle(DigestEntry.accentColor))
                    .frame(width: 14, height: 14)
                    .widgetAccentable(!isRead)
                Text(item.title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(ReadStyle.title(isRead))
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(SourceStyle.name(for: item.sourceID))
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .layoutPriority(1)
            }
            .lineLimit(1)
            .frame(height: 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .readAccessibilityValue(isRead)
    }
}

/// Every story of the day was opened.
private struct FinishedView: View {
    enum Layout { case stacked, row }
    let layout: Layout

    var body: some View {
        let stack = layout == .stacked
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        stack {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(DigestEntry.accentColor.gradient)
                .widgetAccentable()
            VStack(alignment: layout == .stacked ? .center : .leading, spacing: 2) {
                Text("All done for today")
                    .font(.system(size: 14, weight: .bold))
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

/// The same paper as the other widget, in the morning's orange; the small size shows its story's photo.
struct DigestBackdrop: View {
    let entry: DigestEntry
    let context: WidgetContext

    var body: some View {
        WidgetBackdrop(entry: context.isSmall ? entry.nextStory : entry.news, context: context,
                       accentColor: DigestEntry.accentColor)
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
