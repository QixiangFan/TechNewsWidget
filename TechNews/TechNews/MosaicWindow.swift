import NewsKit
import SwiftUI

/// The Mosaic look of the window: a sidebar with every page, and stories that fill the rest from edge to edge.
struct MosaicWindow: View {
    let model: WindowModel

    static let gap: CGFloat = 3

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(model: model)
                .frame(width: 208)
            GeometryReader { proxy in
                ScrollView {
                    content(width: proxy.size.width, height: proxy.size.height)
                }
                .withoutScrollEdgeEffect()
                .id(model.page.id)
            }
            .background(MosaicFill(surface: isEmpty ? .tile : .gap))
            .ignoresSafeArea(edges: .top)
        }
    }

    private var isEmpty: Bool {
        if case .nothing = model.content { true } else { false }
    }

    @ViewBuilder
    private func content(width: CGFloat, height: CGFloat) -> some View {
        let columnCount = max(2, Int(width / 290))
        switch model.content {
        case .loading:
            MosaicSkeleton(columnCount: columnCount, leadHeight: leadHeight(width: width))
        case let .nothing(message):
            PageMessageView(message: message)
                .frame(maxWidth: .infinity, minHeight: height)
        case let .stories(cards):
            if let (lead, rest) = WindowModel.lead(of: cards) {
                // Next to the lead story, if there is room for a column.
                let besideCount = columnCount > 2 ? min(2, rest.count) : 0
                LazyVStack(spacing: Self.gap) {
                    HStack(spacing: Self.gap) {
                        LeadTile(card: lead)
                        if besideCount > 0 {
                            VStack(spacing: Self.gap) {
                                ForEach(rest.prefix(besideCount)) { StoryTile(card: $0) }
                            }
                            // Lines up with the last column of the rows below.
                            .frame(width: (width - Self.gap * CGFloat(columnCount - 1)) / CGFloat(columnCount))
                        }
                    }
                    .frame(height: lead.item.artwork == .photo ? leadHeight(width: width) : 380)
                    ForEach(rows(of: rest.dropFirst(besideCount), columnCount: columnCount), id: \.first?.id) { cards in
                        row(cards, columnCount: columnCount, width: width)
                    }
                }
            }
        }
    }

    private func leadHeight(width: CGFloat) -> CGFloat {
        min(660, max(420, width * 0.6))
    }

    /// Stories with a photo and stories without one fill rows of their own, so no tile stays half empty next to a photo.
    /// A row comes where its first story would.
    private func rows(of cards: ArraySlice<Card>, columnCount: Int) -> [[Card]] {
        var rows: [[Card]] = []
        /// The row being filled, for either kind.
        var open: [Bool: Int] = [:]
        for card in cards {
            let hasPhoto = card.item.artwork == .photo
            if let index = open[hasPhoto], rows[index].count < columnCount {
                rows[index].append(card)
            } else {
                open[hasPhoto] = rows.count
                rows.append([card])
            }
        }
        return rows
    }

    /// Tiles of the same height; a short last row is filled up. Rows without any photo are lower.
    private func row(_ cards: [Card], columnCount: Int, width: CGFloat) -> some View {
        let columnWidth = width / CGFloat(columnCount)
        let hasPhotos = cards.contains { $0.item.artwork == .photo }
        return HStack(spacing: Self.gap) {
            ForEach(cards) { StoryTile(card: $0) }
            ForEach(cards.count..<max(cards.count, columnCount), id: \.self) { _ in
                MosaicFill(surface: .tile)
            }
        }
        .frame(height: hasPhotos ? columnWidth * 0.54 + 124 : 190)
    }
}

/// The lead story: its photo over a dark panel with the title.
private struct LeadTile: View {
    let card: Card

    private var hasPhoto: Bool { card.item.artwork == .photo }

    var body: some View {
        StoryButton(card: card) { isHovered in
            VStack(alignment: .leading, spacing: 0) {
                if hasPhoto {
                    StoryPhoto(card: card, width: 1600, isHovered: isHovered)
                }
                VStack(alignment: .leading, spacing: 11) {
                    if !hasPhoto {
                        Spacer(minLength: 0)
                        if card.item.artwork == .avatar {
                            Avatar(card: card, size: 64)
                        } else if let rank = card.rank {
                            RankNumber(rank: rank, size: 72)
                        }
                    }
                    StoryTitle(card: card, size: hasPhoto ? 28 : 38, weight: .bold)
                    if !hasPhoto, let summary = card.item.summary {
                        Text(summary)
                            .font(.system(size: 15))
                            .lineSpacing(4)
                            .lineLimit(4)
                            .multilineTextAlignment(.leading)
                            .foregroundStyle(ReadStyle.summary(card.isRead))
                    }
                    StoryByline(card: card, size: 13)
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onDarkSurface()
            .background(MosaicFill(surface: .block))
        }
    }
}

/// A photo over its title, or a tile of text.
private struct StoryTile: View {
    let card: Card

    private var hasPhoto: Bool { card.item.artwork == .photo }

    var body: some View {
        StoryButton(card: card) { isHovered in
            VStack(alignment: .leading, spacing: 0) {
                if hasPhoto {
                    StoryPhoto(card: card, width: 800, isHovered: isHovered)
                }
                text
                    .padding(.horizontal, 18)
                    .padding(.top, hasPhoto ? 14 : 18)
                    .padding(.bottom, 16)
                    // The photo takes what the text leaves; a tile of text fills its place.
                    .frame(maxWidth: .infinity, maxHeight: hasPhoto ? nil : .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(MosaicFill(surface: .tile))
            .overlay(Color.primary.opacity(isHovered && !hasPhoto ? 0.04 : 0))
        }
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 8) {
            if card.item.artwork == .avatar {
                Avatar(card: card, size: 32)
            } else if let rank = card.rank {
                RankNumber(rank: rank, size: 26)
            }
            StoryTitle(card: card, size: hasPhoto ? 15 : 17, lineLimit: hasPhoto ? 2 : 3)
            if !hasPhoto {
                if let summary = card.item.summary {
                    Text(summary)
                        .font(.system(size: 13))
                        .lineSpacing(3.5)
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(ReadStyle.summary(card.isRead))
                }
                Spacer(minLength: 0)
            }
            StoryByline(card: card)
                .layoutPriority(1)
        }
    }
}

// MARK: - Sidebar

private struct Sidebar: View {
    let model: WindowModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(model.pages.enumerated()), id: \.element.id) { index, page in
                if startsTopics(at: index) {
                    HStack {
                        Text("Topics")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            SettingsTab.open(.topics, with: openSettings)
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                                .frame(width: 22, height: 22)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Add or edit topics")
                        .accessibilityLabel(Text("Add or edit topics"))
                    }
                    .padding(.leading, 10)
                    .padding(.trailing, 4)
                    .padding(.top, 18)
                    .padding(.bottom, 2)
                }
                SidebarRow(title: page.title, symbolName: page.symbolName, count: model.counts[page.id],
                           isSelected: page == model.page) {
                    model.selection = page.id
                }
                .keyboardShortcut(page.shortcut(among: model.pages))
                .padding(.bottom, page == .saved ? 12 : 0)
            }
            if !model.pages.contains(where: \.isTopic) {
                SidebarRow(title: Text("New Topic"), symbolName: "plus", count: nil, isSelected: false) {
                    SettingsTab.open(.topics, with: openSettings)
                }
                .foregroundStyle(.secondary)
                .padding(.top, 12)
            }
            Spacer(minLength: 12)
            VStack(alignment: .leading, spacing: 5) {
                StatusLine(news: model.news)
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .padding(.bottom, 6)
            SidebarRow(title: Text("Settings"), symbolName: "gearshape", count: nil, isSelected: false) {
                openSettings()
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .background(MosaicFill(surface: .tile).ignoresSafeArea())
    }

    private func startsTopics(at index: Int) -> Bool {
        model.pages[index].isTopic && !model.pages[index - 1].isTopic
    }
}

private extension WindowPage {
    var isTopic: Bool {
        if case .section(.topic) = self { true } else { false }
    }
}

private struct SidebarRow: View {
    let title: Text
    let symbolName: String
    let count: String?
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: symbolName)
                    .font(.system(size: 13))
                    .frame(width: 20)
                title
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let count {
                    Text(verbatim: count)
                        .font(.system(size: 11.5).monospacedDigit())
                        .opacity(0.6)
                }
            }
            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isSelected ? AnyShapeStyle(selectionColor) : AnyShapeStyle(.primary.opacity(isHovered ? 0.06 : 0)))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var selectionColor: Color {
        colorScheme == .dark ? .white.opacity(0.16) : MosaicSurface.block.color(.light)
    }
}
