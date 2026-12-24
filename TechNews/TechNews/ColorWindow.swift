import NewsKit
import SwiftUI

/// The Color look of the window: the lead story's photo fades into a field of its own color, which also tints the page
/// under it. The tabs lie on the field, and on the page's color once the lead story is scrolled away.
struct ColorWindow: View {
    let model: WindowModel
    /// True while the tabs are over the lead story, so the toolbar's buttons can match.
    @Binding var isAtTop: Bool

    @Environment(\.colorScheme) private var colorScheme
    /// The color of the lead story's photo, once it is there.
    @State private var photoTone: (url: URL, tone: PhotoTone)?

    static let margin: CGFloat = 40
    static let barHeight: CGFloat = 52
    private let columns = [GridItem(.adaptive(minimum: 215, maximum: 420), spacing: 30, alignment: .top)]

    var body: some View {
        let lead = lead
        let tone = lead.flatMap(tone(of:)) ?? model.page.tone
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero(tone: tone)
                    .onGeometryChange(for: Bool.self) { proxy in
                        proxy.frame(in: .scrollView).maxY > Self.barHeight
                    } action: { isAtTop = $0 }
                page
                    .padding(.horizontal, Self.margin)
                    .padding(.top, 32)
                    .padding(.bottom, 40)
            }
        }
        .withoutScrollEdgeEffect()
        // Starts every page at its top.
        .id(model.page.id)
        .ignoresSafeArea(edges: .top)
        .overlay(alignment: .top) {
            PageTabs(model: model)
                .frame(height: Self.barHeight)
                .padding(.leading, 96)
                .padding(.trailing, 112)
                .foregroundStyle(isAtTop ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .background {
                    if !isAtTop {
                        tone.page(colorScheme)
                            .overlay(alignment: .bottom) { Rectangle().fill(.primary.opacity(0.08)).frame(height: 0.5) }
                    }
                }
                .ignoresSafeArea(edges: .top)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 14) {
                Spacer(minLength: 0)
                StatusLine(news: model.news)
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, Self.margin)
            .frame(height: 28)
            .background(tone.page(colorScheme))
        }
        .background(tone.page(colorScheme))
        .animation(.easeOut(duration: 0.4), value: tone)
        .task(id: lead?.id) { await findTone(of: lead) }
        .onChange(of: model.page.id) { isAtTop = true }
    }

    // MARK: Lead story

    private var lead: Card? {
        guard case let .stories(cards) = model.content else { return nil }
        return WindowModel.lead(of: cards)?.lead
    }

    @ViewBuilder
    private func hero(tone: PhotoTone) -> some View {
        if let lead {
            StoryButton(card: lead) { _ in
                ColorHero(card: lead, tone: tone)
            }
        } else {
            tone.field
                .frame(height: 392)
                .overlay(alignment: .bottomLeading) {
                    switch model.content {
                    case .loading:
                        HeroTextSkeleton()
                            .padding(Self.margin)
                    default:
                        EmptyView()
                    }
                }
        }
    }

    /// Small copy of the photo, which the cards and widgets of the same story may have loaded already.
    private func toneURL(of card: Card) -> URL? {
        card.item.artwork == .photo ? card.item.photoURL(width: 1600) : nil
    }

    private func tone(of card: Card) -> PhotoTone? {
        guard let url = toneURL(of: card) else { return nil }
        return photoTone?.url == url ? photoTone?.tone : ImageLoader.shared.cachedTone(for: url)
    }

    private func findTone(of card: Card?) async {
        guard let url = card.flatMap(toneURL(of:)), let tone = await ImageLoader.shared.tone(for: url) else { return }
        photoTone = (url, tone)
    }

    // MARK: Page

    @ViewBuilder
    private var page: some View {
        switch model.content {
        case .loading:
            LazyVGrid(columns: columns, alignment: .leading, spacing: 34) {
                ForEach(0..<8, id: \.self) { _ in CardSkeleton() }
            }
            .shimmering()
            .accessibilityLabel(Text("Loading"))
        case let .nothing(message):
            PageMessageView(message: message)
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
        case let .stories(cards):
            let rest = WindowModel.lead(of: cards)?.rest ?? []
            if model.page.section.showsRanks, model.page != .digest {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 380), spacing: 44, alignment: .top)], alignment: .leading, spacing: 24) {
                    ForEach(rest) { RankedRow(card: $0) }
                }
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 34) {
                    ForEach(rest) { ColorCard(card: $0) }
                }
            }
        }
    }
}

/// The lead story: its text at the left on the field, the photo coming out of the field at the right.
private struct ColorHero: View {
    let card: Card
    let tone: PhotoTone

    private var hasPhoto: Bool { card.item.artwork == .photo }

    /// Long titles are set smaller, so they fit their three lines. Chinese characters count twice.
    private var titleSize: CGFloat {
        let length = card.item.title.unicodeScalars.reduce(0) { $0 + ($1.value > 0x2E80 ? 2 : 1) }
        return length > 74 ? 26 : length > 50 ? 30 : 36
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if card.item.artwork == .avatar {
                Avatar(card: card, size: 64)
            } else if let rank = card.rank {
                RankNumber(rank: rank, size: 64)
            }
            if hasPhoto { StoryByline(card: card, size: 13) }
            StoryTitle(card: card, size: titleSize)
            if let summary = card.item.summary {
                Text(summary)
                    .font(.system(size: 14.5))
                    .lineSpacing(4)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(ReadStyle.summary(card.isRead))
            }
            if !hasPhoto { StoryByline(card: card, size: 13) }
        }
        .frame(maxWidth: hasPhoto ? 460 : 720, alignment: .leading)
        .containerRelativeFrame(.horizontal, alignment: .leading) { width, _ in
            // Half of a narrow window, so the photo keeps the other half.
            hasPhoto ? min(460, width / 2) : width - 2 * ColorWindow.margin
        }
        .padding(.horizontal, ColorWindow.margin)
        .padding(.top, ColorWindow.barHeight + 30)
        .padding(.bottom, 38)
        .frame(maxWidth: .infinity, minHeight: hasPhoto ? 392 : 300, alignment: .bottomLeading)
        .onDarkSurface()
        .background {
            GeometryReader { proxy in
                ZStack(alignment: .topTrailing) {
                    tone.field
                    if hasPhoto {
                        RemoteImage(url: card.item.photoURL(width: 1600)) { Color.clear }
                            .readPhoto(card.isRead)
                            .modifier(PhotoFade(edges: .leading))
                            // Starts under the end of the text's lines, where it is still faint.
                            .frame(width: max(proxy.size.width * 0.55, proxy.size.width - 420))
                        tone.headerShade
                            .frame(height: 84)
                    }
                }
            }
        }
        .clipped()
    }
}

/// A story under the lead: picture, title and byline on the page itself. Without a picture its summary takes the
/// picture's place.
private struct ColorCard: View {
    let card: Card

    var body: some View {
        StoryButton(card: card) { isHovered in
            VStack(alignment: .leading, spacing: 11) {
                Group {
                    if card.item.artwork == .photo {
                        StoryPhoto(card: card, width: 800, isHovered: isHovered)
                    } else {
                        SummaryTile(card: card)
                    }
                }
                .aspectRatio(1.72, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                StoryTitle(card: card, size: 15)
                StoryByline(card: card)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}

private struct SummaryTile: View {
    let card: Card
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Rectangle()
            .fill(.white.opacity(colorScheme == .dark ? 0.06 : 0.8))
            .overlay(alignment: .topLeading) {
                VStack(alignment: .leading, spacing: 10) {
                    if card.item.artwork == .avatar {
                        Avatar(card: card, size: 36)
                    }
                    Text(card.item.summary ?? site)
                        .font(.system(size: card.item.summary == nil ? 16 : 13.5))
                        .lineSpacing(4)
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(ReadStyle.summary(card.isRead))
                }
                .padding(16)
            }
    }

    /// "mubi.com", all there is to say about a link without a summary.
    private var site: String {
        let host = card.item.url.host ?? SourceStyle.name(for: card.item.sourceID)
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

/// A Hacker News story: a number, a title and its points.
private struct RankedRow: View {
    let card: Card

    var body: some View {
        StoryButton(card: card) { _ in
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                if let rank = card.rank {
                    RankNumber(rank: rank, size: 22)
                        .frame(width: 32, alignment: .leading)
                }
                VStack(alignment: .leading, spacing: 6) {
                    StoryTitle(card: card, size: 15, lineLimit: 2)
                    StoryByline(card: card)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Tabs

/// The pages by name, then a button that adds a topic. Tabs that don't fit the window scroll.
private struct PageTabs: View {
    let model: WindowModel
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        ViewThatFits(in: .horizontal) {
            tabs
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    tabs
                        .padding(.trailing, 24)
                }
                // Tabs fade out at the edge instead of being cut off.
                .mask {
                    LinearGradient(stops: [.init(color: .black, location: 0.92), .init(color: .clear, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                }
                .onAppear { proxy.scrollTo(model.page.id) }
                .onChange(of: model.page.id) {
                    withAnimation(.smooth) { proxy.scrollTo(model.page.id) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(Array(model.pages.enumerated()), id: \.element.id) { index, page in
                let isSelected = page == model.page
                Button {
                    model.selection = page.id
                } label: {
                    page.shortTitle
                        .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                        .lineLimit(1)
                        .fixedSize()
                        .opacity(isSelected ? 1 : 0.7)
                        .padding(.horizontal, 9)
                        .frame(height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(WindowPage.shortcut(at: index))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .id(page.id)
            }
            Button {
                SettingsTab.open(.topics, with: openSettings)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .medium))
                    .opacity(0.7)
                    .frame(width: 28, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Add or edit topics")
            .accessibilityLabel(Text("Add or edit topics"))
        }
    }
}

extension View {
    /// The photo reaches the top edge as it is, without the blur macOS 26 lays under the toolbar.
    @ViewBuilder
    func withoutScrollEdgeEffect() -> some View {
        if #available(macOS 26.0, *) {
            scrollEdgeEffectHidden(true, for: .top)
        } else {
            self
        }
    }
}
