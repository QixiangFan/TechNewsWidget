import AppKit
import NewsKit
import SwiftUI
import WidgetKit

// The Mosaic look: pictures and panels that fill the widget to its edges, with thin gaps between them. No text sits on
// a photo.

enum MosaicMetrics {
    static let gap: CGFloat = 2
    /// The header with the space above and below it.
    static let headerHeight: CGFloat = 42
    /// The medium size's lead picture.
    static let leadWidth: CGFloat = 138
    /// The small size's photo.
    static let smallPhotoHeight: CGFloat = 80
}

/// The rich style's page, which fills the whole widget and leaves room for the header (see `WidgetFrame`).
struct MosaicPage: View {
    let stories: [Story]
    let entry: NewsEntry
    let context: WidgetContext
    /// In place of the header's on the small size; the section's unless given.
    var symbolName: String?

    private var showsSource: Bool { entry.section.mixesSources }

    var body: some View {
        if let lead = stories.first {
            let rest = Array(stories.dropFirst())
            switch context.family {
            case .systemSmall:
                small(lead)
            case .systemLarge:
                VStack(spacing: MosaicMetrics.gap) {
                    leadPanel(lead, titleSize: 16, textOnlySizes: (24, 20, 16))
                    if rest.count > 2 {
                        grid(rest, pictureHeight: nil)
                            .frame(height: 162)
                    } else {
                        grid(rest, pictureHeight: 58)
                            .frame(height: 126)
                    }
                }
            case .systemExtraLarge:
                HStack(spacing: MosaicMetrics.gap) {
                    leadPanel(lead, titleSize: 19, textOnlySizes: (30, 24, 20))
                    grid(rest, pictureHeight: 88)
                }
            default:
                medium(lead, rest)
            }
        }
    }

    // MARK: Sizes

    private func small(_ story: Story) -> some View {
        let photo = entry.photo(of: story)
        return VStack(alignment: .leading, spacing: 0) {
            StoryButton(story: story, section: entry.section) {
                VStack(alignment: .leading, spacing: 0) {
                    if let photo {
                        picture(photo, of: story)
                            .frame(height: MosaicMetrics.smallPhotoHeight)
                    } else {
                        Avatar(data: story.item.artwork == .avatar ? entry.thumbnails[story.id] : nil, size: 28, isRead: story.isRead)
                            .padding([.top, .leading], 14)
                    }
                    StoryText(story: story, showsSource: showsSource,
                              variants: photo == nil
                                  ? [.init(size: 18, summaryLines: 2), .init(size: 16, summaryLines: 1), .init(size: 14.5), .init(size: 13, titleLines: 5)]
                                  : [.init(size: 14), .init(size: 12.5, titleLines: 2)],
                              markSize: 24, showsByline: false)
                        .padding(.horizontal, 14)
                        .padding(.top, photo == nil && story.item.artwork != .avatar ? 14 : 9)
                        .frame(maxHeight: .infinity, alignment: .topLeading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            // Not part of the button above, so it doesn't reach under the page buttons next to it.
            HStack(spacing: 5) {
                Image(systemName: symbolName ?? entry.section.outlineSymbolName)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)
                Byline(item: story.item, showsSource: showsSource)
            }
            .frame(height: 20)
            .padding(.leading, 14)
            .padding(.trailing, 14 + 40)
            .padding(.bottom, 12)
        }
        .onDarkSurface(context.isFullColor)
        .background { surface(.block) }
    }

    private func medium(_ lead: Story, _ rest: [Story]) -> some View {
        let photo = entry.photo(of: lead)
        return HStack(spacing: 0) {
            StoryButton(story: lead, section: entry.section) {
                Group {
                    if let photo {
                        picture(photo, of: lead)
                    } else {
                        textPanel(lead, variants: [.init(size: 17), .init(size: 15), .init(size: 13, titleLines: 6)])
                            .padding(14)
                            .onDarkSurface(context.isFullColor)
                            .background { surface(.block) }
                    }
                }
                .frame(width: MosaicMetrics.leadWidth)
                .frame(maxHeight: .infinity)
            }
            VStack(alignment: .leading, spacing: 10) {
                ForEach(photo == nil ? rest : [lead] + rest) { story in
                    StoryButton(story: story, section: entry.section) {
                        StoryText(story: story, showsSource: showsSource,
                                  variants: photo == nil
                                      ? [.init(size: 13, summaryLines: 4), .init(size: 13, summaryLines: 2), .init(size: 12.5, summaryLines: 1), .init(size: 12.5, titleLines: 4)]
                                      : [.init(size: 12.5, titleLines: 2)],
                                  bylineSize: 9)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, MosaicMetrics.headerHeight)
            .padding(.bottom, 8)
            .background { surface(.tile) }
        }
    }

    /// The large sizes' lead story: the header's room and the title on a dark panel, over the photo.
    private func leadPanel(_ story: Story, titleSize: CGFloat, textOnlySizes: (CGFloat, CGFloat, CGFloat)) -> some View {
        StoryButton(story: story, section: entry.section) {
            if let photo = entry.photo(of: story) {
                VStack(spacing: 0) {
                    StoryText(story: story, showsSource: showsSource,
                              variants: [.init(size: titleSize, titleLines: 2)],
                              weight: .bold, bylineSize: 10)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 14)
                        .padding(.bottom, 11)
                    picture(photo, of: story)
                }
            } else {
                textPanel(story, variants: [
                    .init(size: textOnlySizes.0, summaryLines: 3), .init(size: textOnlySizes.1, summaryLines: 2),
                    .init(size: textOnlySizes.2, summaryLines: 1), .init(size: textOnlySizes.2, titleLines: 3),
                ])
                .padding(.horizontal, 14)
                .padding(.bottom, 13)
            }
        }
        // Outside the button, so it doesn't reach under the page buttons.
        .padding(.top, MosaicMetrics.headerHeight)
        .onDarkSurface(context.isFullColor)
        .background { surface(.block) }
    }

    /// Two columns of tiles.
    private func grid(_ stories: [Story], pictureHeight: CGFloat?) -> some View {
        VStack(spacing: MosaicMetrics.gap) {
            ForEach(Array(stride(from: 0, to: stories.count, by: 2)), id: \.self) { start in
                HStack(spacing: MosaicMetrics.gap) {
                    ForEach(stories[start..<min(start + 2, stories.count)]) { story in
                        tile(story, pictureHeight: pictureHeight)
                    }
                    if start + 1 == stories.count, start > 0 {
                        surface(.tile)
                    }
                }
            }
        }
    }

    // MARK: Pieces

    private func tile(_ story: Story, pictureHeight: CGFloat?) -> some View {
        let photo = pictureHeight == nil ? nil : entry.photo(of: story)
        return StoryButton(story: story, section: entry.section) {
            VStack(spacing: 0) {
                if let photo {
                    picture(photo, of: story)
                        .frame(height: pictureHeight)
                }
                textPanel(story, variants: photo == nil && pictureHeight != nil
                    ? [.init(size: 14, summaryLines: 3), .init(size: 13, summaryLines: 2), .init(size: 12.5, summaryLines: 1), .init(size: 12, titleLines: 4)]
                    : [.init(size: 12.5, titleLines: 2), .init(size: 11.5, titleLines: 2)])
                    .padding(.horizontal, 12)
                    .padding(.top, 9)
                    .padding(.bottom, 10)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background { surface(.tile) }
    }

    /// The text at the top and the byline at the bottom.
    private func textPanel(_ story: Story, variants: [StoryText.Variant]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Avatar(data: story.item.artwork == .avatar ? entry.thumbnails[story.id] : nil, size: 26, isRead: story.isRead)
            StoryText(story: story, showsSource: showsSource, variants: variants, markSize: 20, showsByline: false)
                .frame(maxHeight: .infinity, alignment: .topLeading)
            Byline(item: story.item, showsSource: showsSource)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func picture(_ photo: NSImage, of story: Story) -> some View {
        FilledImage(image: photo)
            .opacity(story.isRead ? ReadStyle.fadedOpacity : 1)
    }

    /// Nothing where the system draws its own background.
    @ViewBuilder
    private func surface(_ surface: MosaicSurface) -> some View {
        if context.isFullColor {
            MosaicFill(surface: surface)
        } else {
            Color.clear
        }
    }
}
