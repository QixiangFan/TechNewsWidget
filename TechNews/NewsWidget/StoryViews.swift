import AppIntents
import AppKit
import NewsKit
import SwiftUI
import WidgetKit

// What both looks build their pages from.

/// An item with its position in a ranked category, and whether it was opened already.
struct Story: Identifiable {
    let item: NewsItem
    var rank: Int?
    var isRead = false

    var id: String { item.id }
}

extension NewsEntry {
    var stories: [Story] {
        items.map { Story(item: $0, rank: ranks[$0.id], isRead: readIDs.contains($0.id)) }
    }

    /// The news photo of `story`; nil for avatars and stories without a picture.
    func photo(of story: Story?) -> NSImage? {
        guard style == .rich, let story, story.item.artwork == .photo else { return nil }
        return thumbnails[story.id].flatMap(NSImage.init(data:))
    }
}

/// Opens the story. The label's whole area is clickable.
struct StoryButton<Label: View>: View {
    let story: Story
    let section: NewsSection
    @ViewBuilder let label: Label

    var body: some View {
        Button(intent: OpenArticleIntent(url: story.item.url, section: section)) {
            label
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .readAccessibilityValue(story.isRead)
    }
}

/// "IT之家 18:08": the outlet when the category mixes several, then the detail line (Hacker News points, GitHub
/// stars) or the time.
struct Byline: View {
    let item: NewsItem
    let showsSource: Bool
    var size: CGFloat = 9.5

    var body: some View {
        // Where else it ran, then the time, are left out rather than cut short.
        ViewThatFits(in: .horizontal) {
            if let otherReports = item.otherReportsLabel {
                line(meta: meta, otherReports: otherReports)
            }
            line(meta: meta, otherReports: nil)
            if showsSource {
                line(meta: nil, otherReports: nil)
            } else if let meta {
                // "mubi.com · ▲680 · 💬352" without the site, then the points alone.
                let parts = meta.components(separatedBy: " · ")
                line(meta: parts.suffix(2).joined(separator: " · "), otherReports: nil)
                line(meta: parts.suffix(2).first, otherReports: nil)
            }
        }
        .font(.system(size: size))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    private var meta: String? { item.detail ?? item.date?.newsTimestamp() }

    private func line(meta: String?, otherReports: LocalizedStringResource?) -> some View {
        HStack(spacing: 5) {
            if showsSource {
                Text(SourceStyle.name(for: item.sourceID))
                    .fontWeight(.semibold)
                    .widgetAccentable()
            }
            if let meta { Text(meta) }
            if let otherReports { Text(otherReports) }
        }
    }
}

/// A story set as text: its rank or avatar, then the largest variant of title and summary that fits, then the byline.
struct StoryText: View {
    struct Variant: Hashable {
        let size: CGFloat
        /// Without a limit the variant only fits when the title shows whole; the last one should have a limit.
        var titleLines: Int?
        var summaryLines = 0
    }

    let story: Story
    let showsSource: Bool
    let variants: [Variant]
    var weight = Font.Weight.semibold
    /// The rank's or avatar's size; none is shown without it.
    var markSize: CGFloat?
    var showsByline = true
    var bylineSize: CGFloat = 9.5

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .vertical) {
                ForEach(variants, id: \.self) { variant in
                    text(variant)
                }
            }
            if showsByline {
                Byline(item: story.item, showsSource: showsSource, size: bylineSize)
            }
        }
    }

    private func text(_ variant: Variant) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let markSize, let rank = story.rank {
                RankNumber(rank: rank, size: markSize)
            }
            Text(story.item.title)
                .font(.system(size: variant.size, weight: weight, design: story.item.titleDesign))
                .lineSpacing(variant.size * 0.08)
                .foregroundStyle(ReadStyle.title(story.isRead))
                .lineLimit(variant.titleLines)
                .fixedSize(horizontal: false, vertical: true)
            if variant.summaryLines > 0, let summary = story.item.summary {
                Text(summary)
                    .font(.system(size: max(10.5, variant.size * 0.68)))
                    .lineLimit(variant.summaryLines)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(ReadStyle.summary(story.isRead))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A story's position on the Hacker News front page.
struct RankNumber: View {
    let rank: Int
    let size: CGFloat

    var body: some View {
        Text(rank, format: .number)
            .font(.system(size: size, weight: .light).monospacedDigit())
            .widgetAccentable()
            .accessibilityHidden(true)
            .foregroundStyle(.tertiary)
    }
}

/// A GitHub owner's picture.
struct Avatar: View {
    let data: Data?
    let size: CGFloat
    var isRead = false

    var body: some View {
        if let image = data.flatMap(NSImage.init(data:)) {
            FilledImage(image: image)
                .frame(width: size, height: size)
                .clipShape(Circle())
                .opacity(isRead ? ReadStyle.fadedOpacity : 1)
                .accessibilityHidden(true)
        }
    }
}

/// A picture cropped to fill its frame.
///
/// `.scaledToFill()` would lay the image out larger than its frame and only clip what is drawn,
/// but on the desktop WidgetKit treats the whole image as being under the pointer: the large
/// widget's lead photo reached up over the header, so clicking the page buttons opened the app
/// instead. Cropping the bitmap to the frame's shape keeps the image exactly the size of its frame.
struct FilledImage: View {
    let image: NSImage

    var body: some View {
        GeometryReader { proxy in
            Image(nsImage: image.cropped(toAspectRatioOf: proxy.size))
                .resizable()
                .desaturatedInTintedAppearance()
        }
    }
}

private extension NSImage {
    /// The centered part of the image that has the aspect ratio of `size`, without its outermost edge: some outlets'
    /// pictures come with a thin white border.
    func cropped(toAspectRatioOf size: CGSize) -> NSImage {
        guard size.width > 0, size.height > 0,
              let whole = cgImage(forProposedRect: nil, context: nil, hints: nil) else { return self }
        let edge = CGSize(width: CGFloat(whole.width) * 0.02, height: CGFloat(whole.height) * 0.04)
        let bitmap = whole.cropping(to: CGRect(x: 0, y: 0, width: whole.width, height: whole.height)
            .insetBy(dx: edge.width, dy: edge.height).integral) ?? whole
        let width = CGFloat(bitmap.width)
        let height = CGFloat(bitmap.height)
        let aspectRatio = size.width / size.height
        let crop = width / height > aspectRatio
            ? CGRect(x: (width - height * aspectRatio) / 2, y: 0, width: height * aspectRatio, height: height)
            : CGRect(x: 0, y: (height - width / aspectRatio) / 2, width: width, height: width / aspectRatio)
        guard let cropped = bitmap.cropping(to: crop.integral) else { return self }
        return NSImage(cgImage: cropped, size: .zero)
    }
}

extension Image {
    /// Keeps photos recognizable in the tinted and clear widget appearances (macOS 15 and later)
    /// instead of letting the system flatten them into the tint color.
    @ViewBuilder
    func desaturatedInTintedAppearance() -> some View {
        if #available(macOS 15.0, *) {
            widgetAccentedRenderingMode(.desaturated)
        } else {
            self
        }
    }
}
