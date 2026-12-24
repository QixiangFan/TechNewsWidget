import AppIntents
import AppKit
import NewsKit
import SwiftUI
import WidgetKit

/// Entry point of the widget's view. Reads WidgetKit's environment once and hands it down,
/// so every layout below is a plain view that also renders outside a widget (previews, tests).
struct NewsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground
    let entry: NewsEntry

    var body: some View {
        let context = WidgetContext(family: family, isFullColor: renderingMode == .fullColor && showsBackground)
        WidgetContent(entry: entry, context: context)
            .containerBackground(for: .widget) {
                WidgetBackdrop(entry: entry, context: context)
            }
    }
}

/// What the layouts need to know about where they are drawn.
struct WidgetContext {
    var family: WidgetFamily
    /// False in the vibrant and tinted appearances (e.g. the desktop while another app is active),
    /// where the system desaturates everything and replaces the background. Text is then never
    /// placed over a photo, so it stays legible.
    var isFullColor: Bool

    var isSmall: Bool { family == .systemSmall }
}

extension NewsEntry {
    /// Changes when new headlines arrive, which replaces the whole page strip.
    var contentID: String {
        "\(section.id)-\(fetchedAt?.timeIntervalSince1970 ?? 0)"
    }
}

/// The news widget: its header, and the stories of the current page in the chosen style and look.
struct WidgetContent: View {
    let entry: NewsEntry
    let context: WidgetContext

    var body: some View {
        WidgetFrame(entry: entry, context: context, position: entry.position) {
            if WidgetLayout(entry: entry, context: context).showsHeaderInFooter {
                if entry.pageCount > 1 {
                    PageButtons(section: entry.section)
                }
            } else {
                WidgetHeader(entry: entry, context: context)
            }
        } page: {
            switch (entry.style, entry.look) {
            case (.headlines, _): HeadlineList(entry: entry, context: context)
            case (.rich, .color): ColorPage(stories: entry.stories, entry: entry, context: context)
            case (.rich, .mosaic): MosaicPage(stories: entry.stories, entry: entry, context: context)
            }
        }
    }
}

/// Where the header goes, and what lies under it.
struct WidgetLayout {
    /// The widget draws its own margins (see `contentMarginsDisabled()` in `NewsWidget`), within the 11–16 pt range
    /// of Apple's guidelines.
    static let margin: CGFloat = 14

    let entry: NewsEntry
    let context: WidgetContext

    /// The mosaic's panels run to the edges; every other page keeps to the margins.
    var fillsWidget: Bool { entry.look == .mosaic && entry.style == .rich && !entry.items.isEmpty }
    /// The small mosaic has room for the page buttons only, at the end of its last line.
    var showsHeaderInFooter: Bool { fillsWidget && context.isSmall }
}

/// A header over a page. Both widgets are built with it.
struct WidgetFrame<Header: View, Page: View>: View {
    let entry: NewsEntry
    let context: WidgetContext
    /// See `PageStrip`.
    let position: Int
    @ViewBuilder let header: Header
    @ViewBuilder let page: Page

    var body: some View {
        content
            .animation(.smooth(duration: 0.55), value: "\(entry.contentID)-\(position)")
            .redacted(reason: entry.isPlaceholder ? .placeholder : [])
    }

    @ViewBuilder
    private var content: some View {
        let layout = WidgetLayout(entry: entry, context: context)
        if layout.fillsWidget {
            ZStack(alignment: layout.showsHeaderInFooter ? .bottomTrailing : context.family == .systemMedium ? .topTrailing : .topLeading) {
                strip
                header
                    .padding(.horizontal, WidgetLayout.margin)
                    .padding(.vertical, layout.showsHeaderInFooter ? 12 : 13)
                    .frame(maxWidth: headerWidth)
                    // The medium size's header is on a light panel, the others on a dark one.
                    .onDarkSurface(context.isFullColor && context.family != .systemMedium)
            }
        } else if entry.look == .mosaic {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.horizontal, WidgetLayout.margin)
                    .padding(.top, 11)
                    .padding(.bottom, 7)
                    .onDarkSurface(context.isFullColor)
                    .background { if context.isFullColor { MosaicFill(surface: .block) } }
                stories
                    .padding(.horizontal, WidgetLayout.margin)
                    .padding(.top, 10)
                    .padding(.bottom, 12)
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                header
                stories
            }
            .padding(WidgetLayout.margin)
            .onDarkSurface(context.isFullColor)
        }
    }

    @ViewBuilder
    private var stories: some View {
        if entry.items.isEmpty {
            EmptyStateView(isSmall: context.isSmall, reason: entry.emptyReason)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            strip
        }
    }

    private var strip: some View {
        PageStrip(position: position) { page }
            .id(entry.contentID)
            .transition(.push(from: .trailing))
            .invalidatableContent()
    }

    private var headerWidth: CGFloat? {
        switch context.family {
        case .systemSmall: nil
        case .systemMedium: 344 - MosaicMetrics.leadWidth
        case .systemExtraLarge: (704 - MosaicMetrics.gap) / 2
        default: .infinity
        }
    }
}

/// The current page between two empty neighbors, one page width to either side. Turning the page
/// moves the strip instead of swapping the page: the pages keep their identity from one timeline
/// entry to the next, so WidgetKit slides them in the direction of the button, also when the
/// pages wrap around, and fades the stories in and out on the way.
///
/// The strip takes exactly the height left under the header. A page that runs long overflows at
/// the bottom instead of making the content taller than the widget, which WidgetKit would then
/// center, pushing the header past the top edge.
struct PageStrip<Page: View>: View {
    let position: Int
    @ViewBuilder let page: Page

    var body: some View {
        GeometryReader { proxy in
            ForEach(position - 1 ... position + 1, id: \.self) { slot in
                Group {
                    if slot == position {
                        page
                            .transition(.opacity)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                .offset(x: CGFloat(slot - position) * proxy.size.width)
            }
        }
    }
}

// MARK: - Header

/// Category, update time, page position and the page buttons.
struct WidgetHeader: View {
    let entry: NewsEntry
    let context: WidgetContext

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: entry.section.outlineSymbolName)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .widgetAccentable()
            (context.isSmall ? entry.section.shortTitle : entry.section.title)
                .font(.system(size: 11, weight: .semibold))
                .lineLimit(1)
                .layoutPriority(1)
            // The stack's spacing already leaves 10 pt around the spacer; an extra minimum would
            // cut "Hacker News" short next to the page buttons in the small widget.
            if !context.isSmall {
                ViewThatFits(in: .horizontal) {
                    status(showsTime: true, showsPages: true)
                    status(showsTime: false, showsPages: true)
                    status(showsTime: false, showsPages: false)
                }
            } else {
                Spacer(minLength: 0)
            }
            if entry.pageCount > 1 {
                PageButtons(section: entry.section)
            }
        }
        .frame(height: 20)
    }

    private func status(showsTime: Bool, showsPages: Bool) -> some View {
        HStack(spacing: 5) {
            if showsTime, let fetchedAt = entry.fetchedAt {
                Text(fetchedAt, format: .dateTime.hour().minute())
                    .font(.system(size: 10).monospacedDigit())
                    .fixedSize()
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text("Updated \(fetchedAt.formatted(date: .omitted, time: .shortened))"))
            }
            Spacer(minLength: 0)
            if showsPages, entry.pageCount > 1 {
                PageIndicator(page: entry.page, count: entry.pageCount)
                    .fixedSize()
            }
        }
    }
}

/// Elongated dots for a few pages, a progress bar with a counter for many.
struct PageIndicator: View {
    let page: Int
    let count: Int

    var body: some View {
        Group {
            if count <= 6 {
                HStack(spacing: 3) {
                    ForEach(0..<count, id: \.self) { index in
                        Capsule()
                            .fill(index == page ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary.opacity(0.2)))
                            .frame(width: index == page ? 10 : 4, height: 4)
                    }
                }
            } else {
                HStack(spacing: 5) {
                    Text(verbatim: "\(page + 1)/\(count)")
                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText(value: Double(page)))
                    Capsule()
                        .fill(.primary.opacity(0.2))
                        .frame(width: 28, height: 3)
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(.secondary)
                                .frame(width: max(4, 28 * CGFloat(page + 1) / CGFloat(count)), height: 3)
                        }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Page \(page + 1) of \(count)"))
    }
}

/// Previous and next page in one capsule, like the back and forward buttons of a Mac toolbar.
struct PageButtons: View {
    let section: NewsSection

    var body: some View {
        HStack(spacing: 0) {
            button(PreviousPageIntent(section: section), symbol: "chevron.backward", label: "Previous Page")
            button(NextPageIntent(section: section), symbol: "chevron.forward", label: "Next Page")
        }
        .background(Capsule().fill(.primary).opacity(0.13))
    }

    private func button(_ intent: some AppIntent, symbol: String, label: LocalizedStringResource) -> some View {
        Button(intent: intent) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .heavy))
                .frame(width: 18, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
    }
}

// MARK: - Background and empty state

/// The widget's background: a color field with the lead story's photo, or what shows between the mosaic's panels.
struct WidgetBackdrop: View {
    let entry: NewsEntry
    let context: WidgetContext
    /// The section's unless given.
    var fallbackTone: PhotoTone?
    var largePhotoHeight = ColorBackdrop.newsPhotoHeight

    var body: some View {
        switch entry.look {
        case .color:
            ColorBackdrop(entry: entry, context: context, fallbackTone: fallbackTone ?? entry.section.tone,
                          largePhotoHeight: largePhotoHeight)
        case .mosaic:
            MosaicFill(surface: WidgetLayout(entry: entry, context: context).fillsWidget ? .gap : .tile)
        }
    }
}

/// Why a widget has no stories to show.
enum EmptyReason {
    /// Nothing could be downloaded, or every story is muted.
    case noNews
    /// Every source of the category is turned off in the app's settings.
    case sourcesOff
    /// The widget is set to a topic, and there are none in the app's settings.
    case noTopics
    /// No story mentions one of the topic's words.
    case nothingOnTopic
}

struct EmptyStateView: View {
    let isSmall: Bool
    var reason = EmptyReason.noNews

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: symbolName)
                .font(.system(size: 12, weight: .semibold))
            if !isSmall {
                Text(explanation)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var title: LocalizedStringKey {
        switch reason {
        case .noNews: "No headlines right now"
        case .sourcesOff: "Sources turned off"
        case .noTopics: "No topics yet"
        case .nothingOnTopic: "Nothing on this topic"
        }
    }

    private var explanation: LocalizedStringKey {
        switch reason {
        case .noNews: "The widget will try again soon."
        case .sourcesOff: "Turn them on in TechNews Settings."
        case .noTopics: "Add one in TechNews Settings."
        case .nothingOnTopic: "Stories appear here as soon as one mentions its words."
        }
    }

    private var symbolName: String {
        switch reason {
        case .noNews: "wifi.exclamationmark"
        case .sourcesOff: "eye.slash"
        case .noTopics: "number"
        case .nothingOnTopic: "text.magnifyingglass"
        }
    }
}
