import AppKit
import NewsKit
import SwiftUI
import WidgetKit

// The Color look: the lead story's photo fades into a deep field of its own color, and every text sits on the field.

/// The rich style's page. The stories get 316 × 106 pt under the header on the medium size and 286 pt of height on the
/// large ones. The rows have fixed heights; the lead story takes the rest, its text at the bottom, clear of the photo.
struct ColorPage: View {
    let stories: [Story]
    let entry: NewsEntry
    let context: WidgetContext

    private var showsSource: Bool { entry.section.mixesSources }
    private var photo: NSImage? { entry.photo(of: stories.first) }

    var body: some View {
        if let lead = stories.first {
            let rest = Array(stories.dropFirst())
            switch context.family {
            case .systemSmall:
                leadStory(lead, variants: photo == nil
                    ? [.init(size: 18, summaryLines: 2), .init(size: 16, summaryLines: 2), .init(size: 15, summaryLines: 1), .init(size: 13.5, titleLines: 5)]
                    : context.isFullColor ? [.init(size: 16), .init(size: 14.5), .init(size: 13, titleLines: 3)] : [.init(size: 13, titleLines: 2)],
                          textHeight: photo == nil ? nil : 72)
            case .systemLarge:
                VStack(alignment: .leading, spacing: 15) {
                    leadStory(lead, variants: photo == nil
                        ? [.init(size: 24, summaryLines: 3), .init(size: 21, summaryLines: 2), .init(size: 18, summaryLines: 1), .init(size: 16, titleLines: 3)]
                        : [.init(size: 19), .init(size: 17), .init(size: 15.5, titleLines: 2)],
                              textHeight: photo == nil ? nil : 72)
                    rows(rest, artwork: CGSize(width: 42, height: 32), titleSize: 11.5, titleLines: 1, spacing: 9)
                }
            case .systemExtraLarge:
                HStack(alignment: .top, spacing: 30) {
                    leadStory(lead, variants: photo == nil
                        ? [.init(size: 30, summaryLines: 4), .init(size: 25, summaryLines: 4), .init(size: 21, titleLines: 5, summaryLines: 2)]
                        : [.init(size: 22, summaryLines: 2), .init(size: 19, summaryLines: 2), .init(size: 17, titleLines: 3)],
                              textHeight: photo == nil ? nil : 128)
                    rows(rest, artwork: CGSize(width: 85, height: 62), titleSize: 13, titleLines: 2, spacing: 12)
                }
            default:
                medium(lead, rest.first)
            }
        }
    }

    /// Fills what the rows leave. The photo is in the background (see `ColorBackdrop`), or above the text where the
    /// system replaces the background.
    private func leadStory(_ story: Story, variants: [StoryText.Variant], textHeight: CGFloat?) -> some View {
        StoryButton(story: story, section: entry.section) {
            VStack(alignment: .leading, spacing: 8) {
                if !context.isFullColor, let photo {
                    FilledImage(image: photo)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .opacity(story.isRead ? ReadStyle.fadedOpacity : 1)
                } else {
                    Spacer(minLength: 0)
                }
                if photo == nil {
                    Avatar(data: story.item.artwork == .avatar ? entry.thumbnails[story.id] : nil,
                           size: context.isSmall ? 30 : 44, isRead: story.isRead)
                }
                StoryText(story: story, showsSource: showsSource, variants: variants,
                          markSize: context.isSmall ? 24 : 38, bylineSize: context.isSmall ? 9.5 : 10)
                    .frame(maxHeight: textHeight, alignment: .bottomLeading)
                    .fixedSize(horizontal: false, vertical: textHeight != nil && !context.isFullColor)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }

    private func medium(_ lead: Story, _ second: Story?) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                StoryButton(story: lead, section: entry.section) {
                    StoryText(story: lead, showsSource: showsSource,
                              variants: photo == nil
                                  ? [.init(size: 15, summaryLines: 1), .init(size: 14), .init(size: 13, titleLines: 2)]
                                  : [.init(size: 15.5), .init(size: 14), .init(size: 12.5, titleLines: 2)])
                        .frame(maxHeight: .infinity, alignment: .topLeading)
                }
                if let second {
                    StoryButton(story: second, section: entry.section) {
                        StoryText(story: second, showsSource: showsSource, variants: [.init(size: 11, titleLines: 2)], weight: .regular,
                                  bylineSize: 9)
                            .opacity(0.88)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: photo == nil ? .infinity : 184, maxHeight: .infinity, alignment: .topLeading)
            if !context.isFullColor, let photo {
                FilledImage(image: photo)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .opacity(lead.isRead ? ReadStyle.fadedOpacity : 1)
            }
        }
    }

    private func rows(_ stories: [Story], artwork: CGSize, titleSize: CGFloat, titleLines: Int, spacing: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(stories) { story in
                ColorRow(story: story, entry: entry, artworkSize: artwork, titleSize: titleSize, titleLines: titleLines)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

/// Title and byline, with a small picture at the end of the line.
private struct ColorRow: View {
    let story: Story
    let entry: NewsEntry
    let artworkSize: CGSize
    let titleSize: CGFloat
    let titleLines: Int

    var body: some View {
        StoryButton(story: story, section: entry.section) {
            HStack(spacing: 11) {
                if let rank = story.rank {
                    RankNumber(rank: rank, size: titleSize * 1.5)
                        .frame(width: titleSize * 1.9, alignment: .leading)
                }
                StoryText(story: story, showsSource: entry.section.mixesSources,
                          variants: [.init(size: titleSize, titleLines: titleLines)], weight: .medium)
                if let photo = entry.photo(of: story) {
                    FilledImage(image: photo)
                        .frame(width: artworkSize.width, height: artworkSize.height)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .opacity(story.isRead ? ReadStyle.fadedOpacity : 1)
                } else if story.item.artwork == .avatar {
                    Avatar(data: entry.thumbnails[story.id], size: artworkSize.height - 2, isRead: story.isRead)
                }
            }
            .frame(height: artworkSize.height)
        }
    }
}

/// The field and the photo that fades into it.
struct ColorBackdrop: View {
    let entry: NewsEntry
    let context: WidgetContext
    /// The field's color when the lead story has no photo.
    let fallbackTone: PhotoTone
    static let newsPhotoHeight: CGFloat = 164
    /// How far down the large size's photo reaches.
    var largePhotoHeight = Self.newsPhotoHeight

    var body: some View {
        let lead = entry.stories.first
        let photo = entry.photo(of: lead)
        let tone = photo?.cgImage(forProposedRect: nil, context: nil, hints: nil).map(PhotoTone.init(of:)) ?? fallbackTone
        ZStack(alignment: context.family == .systemMedium ? .topTrailing : .topLeading) {
            tone.field
            if let photo {
                FilledImage(image: photo)
                    .readPhoto(lead?.isRead == true)
                    .modifier(PhotoFade(edges: fadingEdges))
                    .frame(width: photoSize.width, height: photoSize.height)
                // Behind the header.
                tone.headerShade
                    .frame(height: 62)
            }
        }
    }

    private var fadingEdges: Edge.Set {
        switch context.family {
        case .systemMedium: .leading
        case .systemExtraLarge: [.bottom, .trailing]
        default: .bottom
        }
    }

    /// The photo is almost gone where the text begins, so the text stays legible on any photo.
    private var photoSize: (width: CGFloat?, height: CGFloat?) {
        switch context.family {
        case .systemSmall: (nil, 98)
        case .systemMedium: (182, nil)
        case .systemExtraLarge: (430, 246)
        default: (nil, largePhotoHeight)
        }
    }
}
