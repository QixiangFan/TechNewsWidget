import NewsKit
import SwiftUI
import WidgetKit

/// "Headlines Only": as many titles as fit, two columns on the extra-large size.
struct HeadlineList: View {
    let entry: NewsEntry
    let context: WidgetContext

    var body: some View {
        if context.family == .systemExtraLarge {
            let half = (entry.items.count + 1) / 2
            HStack(alignment: .top, spacing: 24) {
                column(entry.stories.prefix(half))
                column(entry.stories.dropFirst(half))
            }
        } else {
            column(entry.stories[...])
        }
    }

    private func column(_ stories: ArraySlice<Story>) -> some View {
        VStack(alignment: .leading, spacing: rowSpacing) {
            ForEach(stories) { story in
                row(story)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func row(_ story: Story) -> some View {
        StoryButton(story: story, section: entry.section) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let rank = story.rank, !context.isSmall {
                    Text(rank, format: .number)
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.tertiary)
                        .frame(width: 16, alignment: .trailing)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 1) {
                    title(of: story)
                        .foregroundStyle(ReadStyle.title(story.isRead))
                        .lineLimit(titleLines)
                    if showsDetail {
                        Text([story.item.detail, story.item.summary].compactMap { $0 }.joined(separator: " · "))
                            .font(.system(size: 10))
                            .foregroundStyle(ReadStyle.summary(story.isRead))
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // A line with the outlet's name in it would be 2 pt taller, too tall for six.
            .frame(height: context.family == .systemMedium ? 14 : nil)
        }
    }

    /// Prefixes the outlet's name when the category mixes several sources.
    private func title(of story: Story) -> Text {
        let title = Text(story.item.title).font(titleFont)
        guard entry.section.mixesSources, !context.isSmall else { return title }
        let source = Text(verbatim: SourceStyle.name(for: story.item.sourceID))
            .font(titleFont.weight(.semibold))
            .foregroundStyle(.secondary)
        return source + Text(verbatim: "  ") + title
    }

    /// Hacker News points and GitHub stars/descriptions under the title, except on the medium
    /// size, which shows more single-line titles instead.
    private var showsDetail: Bool {
        !entry.section.mixesSources && context.family != .systemMedium
    }

    /// Chosen so a full page fits under the header: six one-line rows (14 pt each) in the medium
    /// size's 104 pt, eight rows of up to 28 pt per column in the large sizes' 282 pt.
    private var rowSpacing: CGFloat {
        switch context.family {
        case .systemSmall: 7
        case .systemMedium: 4
        default: 8
        }
    }

    private var titleFont: Font {
        .system(size: context.isSmall ? 11 : 11.5, weight: .medium)
    }

    private var titleLines: Int {
        showsDetail || context.family == .systemMedium ? 1 : 2
    }
}
