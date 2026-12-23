import AppKit
import NewsKit
import SwiftUI

/// Main window: a magazine front page for the selected category or topic, with a masthead, tabs
/// that stay pinned while scrolling, a hero story and a grid of cards. Refresh also reloads the widgets.
/// The most important stories come first unless Settings ask for one source after another.
/// Stories that mention a muted word are left out. The window shares its news with the widgets
/// (see `NewsLibrary`) and downloads headlines again once they are older than the refresh interval chosen in Settings.
/// Stories in the other language show their translation, with the original title under it
/// (see `StoryTranslation`). Stories opened here or in a widget are dimmed (see `ReadingHistory`). The first time
/// TechNews opens, the welcome sheet explains how to add a widget, and the status bar points to a newer release when
/// `UpdateChecker` finds one.
struct ContentView: View {
    @AppStorage(NewsSettings.Key.mutedWords, store: AppGroup.defaults) private var mutedWords = ""
    @AppStorage(NewsSettings.Key.refreshInterval, store: AppGroup.defaults) private var refreshInterval = RefreshInterval.standard
    @AppStorage(NewsSettings.Key.storyOrder, store: AppGroup.defaults) private var storyOrder = StoryOrder.standard
    @AppStorage(NewsSettings.Key.translatesStories, store: AppGroup.defaults) private var translatesStories = true
    @AppStorage(WelcomeView.shownKey) private var welcomeShown = false
    @AppStorage(NewsSettings.Key.topics, store: AppGroup.defaults) private var storedTopics = ""
    @Environment(\.openSettings) private var openSettings
    /// `NewsSection.id` of the selected tab.
    @State private var selectedID = NewsSection.category(.all).id
    @State private var results: [NewsSection: NewsList] = [:]
    @State private var loadingSection: NewsSection?
    /// Translations of the stories shown so far, keyed by original text.
    @State private var translations: [String: String] = [:]
    /// The tab whose cards have played their entrance animation.
    @State private var revealedID: String?

    private let library = NewsLibrary.shared
    private let history = ReadingHistory.shared
    private static let margin: CGFloat = 32
    private static let topID = "top"
    private let columns = [GridItem(.adaptive(minimum: 250, maximum: 420), spacing: 20, alignment: .top)]

    private var sections: [NewsSection] {
        NewsCategory.allCases.map(NewsSection.category) + NewsTopic.decode(storedTopics).map(NewsSection.topic)
    }

    /// What the selected tab shows; the first tab after the selected topic was deleted.
    private var section: NewsSection {
        sections.first { $0.id == selectedID } ?? .category(.all)
    }

    var body: some View {
        let section = section
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Masthead()
                        .padding(.horizontal, Self.margin)
                        .padding(.top, 8)
                        .padding(.bottom, 10)
                        .id(Self.topID)
                    Section {
                        content
                            .padding(.horizontal, Self.margin)
                            .padding(.top, 16)
                            .padding(.bottom, 32)
                    } header: {
                        CategoryBar(sections: sections, selection: Binding(get: { section.id }, set: { selectedID = $0 }))
                            .padding(.horizontal, Self.margin - 6)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.canvas)
                    }
                }
            }
            .onChange(of: section.id) {
                withAnimation(.smooth) {
                    proxy.scrollTo(Self.topID, anchor: .top)
                }
            }
        }
        .background(Color.canvas)
        // Covers the toolbar, so stories end at the category bar instead of scrolling on behind the toolbar.
        .safeAreaInset(edge: .top, spacing: 0) {
            Color.clear
                .frame(height: 0)
                .background(Color.canvas, ignoresSafeAreaEdges: .top)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { statusBar }
        .toolbar {
            ToolbarItem(placement: .primaryAction) { refreshButton }
            ToolbarItem(placement: .primaryAction) {
                SettingsLink {
                    Label("Settings", systemImage: "gearshape")
                }
            }
        }
        .frame(minWidth: 720, minHeight: 560)
        .sheet(isPresented: Binding(get: { !welcomeShown }, set: { welcomeShown = !$0 })) {
            WelcomeView()
        }
        .task(id: section) {
            showCachedNews(of: section)
            await load(section)
            reloadReadStories()
            // The new cards are laid out hidden first, then play their entrance.
            try? await Task.sleep(for: .milliseconds(40))
            revealedID = section.id
        }
        .task(id: TranslationJob(section: section, fetchedAt: results[section]?.fetchedAt, isOn: translatesStories)) {
            await translateStories(of: section)
        }
        .task {
            // Checked every minute rather than timed exactly, so the window also catches up after the Mac sleeps.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                if loadingSection == nil {
                    await load(section)
                }
                reloadReadStories()
            }
        }
        // The widgets mark the stories opened in them while TechNews is in the background.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            reloadReadStories()
        }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if let current = results[section] {
            let words = NewsSettings.lines(mutedWords)
            let stories = current.cards(in: storyOrder, translations: translatesStories ? translations : [:])
                .filter { !$0.item.mentions(anyOf: words) }
            if case let .topic(topic) = section, current.items.isEmpty, current.fetchedAt != nil {
                ContentUnavailableView {
                    Label("Nothing about \(topic.name) right now", systemImage: topic.symbolName)
                } description: {
                    Text("Stories appear here as soon as a title mentions one of the topic's words.")
                } actions: {
                    Button("Edit Topics…") {
                        SettingsTab.open(.topics, with: openSettings)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 60)
            } else if current.items.isEmpty {
                ContentUnavailableView {
                    Label("No headlines right now", systemImage: "wifi.exclamationmark")
                } description: {
                    Text("Check your network connection, then press Refresh.")
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 60)
            } else if stories.isEmpty {
                ContentUnavailableView {
                    Label("Every story here is muted", systemImage: "eye.slash")
                } description: {
                    Text("Each of these headlines mentions one of your muted words.")
                } actions: {
                    Button("Edit Muted Words…") {
                        SettingsTab.open(.content, with: openSettings)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 60)
            } else {
                magazine(stories)
                    .id(section.id)
            }
        } else {
            MagazineSkeleton(columns: columns)
        }
    }

    /// The first story with a photo leads; everything else follows in the grid, in order.
    /// Each story keeps its index in the downloaded list, so ranks count muted stories too.
    private func magazine(_ stories: [Card]) -> some View {
        let hero = stories.first { $0.item.artwork == .photo } ?? stories[0]
        let cards = stories.filter { $0.id != hero.id }
        let isShown = revealedID == section.id
        let reservesSummary = stories.contains { $0.item.summary != nil }
        let reservesDetail = stories.contains { $0.item.detail != nil }
        let reservesOriginal = stories.contains { $0.item.originalTitle != nil }
        return VStack(alignment: .leading, spacing: 26) {
            HeroCard(item: hero.item, showsSource: section.mixesSources, rank: rank(hero.index),
                     isRead: history.isRead(hero.item))
                .modifier(Reveal(index: 0, isShown: isShown))
            LazyVGrid(columns: columns, alignment: .leading, spacing: 22) {
                ForEach(Array(cards.enumerated()), id: \.element.id) { position, card in
                    StoryCard(item: card.item, showsSource: section.mixesSources, rank: rank(card.index),
                              reservesSummary: reservesSummary, reservesDetail: reservesDetail,
                              reservesOriginal: reservesOriginal, isRead: history.isRead(card.item))
                        .modifier(Reveal(index: position + 1, isShown: isShown))
                        .scrollTransition(.animated(.smooth)) { content, phase in
                            content
                                .opacity(phase.isIdentity ? 1 : 0.55)
                                .scaleEffect(phase.isIdentity ? 1 : 0.96)
                        }
                }
            }
        }
    }

    private func rank(_ index: Int) -> Int? {
        section.showsRanks ? index + 1 : nil
    }

    // MARK: Chrome

    private var refreshButton: some View {
        Button {
            Task { await refresh() }
        } label: {
            Label("Refresh", systemImage: "arrow.clockwise")
                .spinning(loadingSection != nil)
        }
        .keyboardShortcut("r")
        .disabled(loadingSection != nil)
    }

    @ViewBuilder
    private var statusBar: some View {
        if let current = results[section] {
            HStack(spacing: 8) {
                Circle()
                    .fill(current.failedSourceIDs.isEmpty ? Color.green : Color.orange)
                    .frame(width: 6, height: 6)
                if let fetchedAt = current.fetchedAt {
                    Text("Updated \(fetchedAt.formatted(date: .omitted, time: .shortened))")
                }
                if !current.failedSourceIDs.isEmpty {
                    let names = current.failedSourceIDs.map { SourceStyle.name(for: $0) }
                    Text("Couldn't reach \(names.formatted(.list(type: .and)))")
                }
                Spacer()
                if let release = UpdateChecker.shared.newerRelease {
                    UpdateNotice(release: release)
                }
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 20)
            .padding(.vertical, 7)
            .background(.bar)
            .overlay(alignment: .top) { Divider() }
        }
    }

    // MARK: Loading

    /// Downloads the category's sources when they are due, or all of them when `requestedAt` says so, and shows
    /// what is there. The widgets show the same news, so they are told about a download.
    private func load(_ section: NewsSection, requestedAt: Date? = nil) async {
        let sources = section.sources
        let interval = refreshInterval.seconds
        guard library.isDue(sources, every: interval, requestedAt: requestedAt) else {
            showCachedNews(of: section)
            return
        }
        loadingSection = section
        let outcome = await library.refresh(sources, every: interval, requestedAt: requestedAt)
        if loadingSection == section {
            loadingSection = nil
        }
        if outcome == .downloaded {
            WidgetReloader.reloadSoon()
        }
        // Shows that nothing could be loaded, rather than an endless skeleton.
        let news = library.list(from: sources, including: section.includes)
        withAnimation(.smooth) {
            results[section] = news
        }
        reloadReadStories()
    }

    /// Shows what the widgets or the window downloaded earlier; nothing when there is none yet.
    private func showCachedNews(of section: NewsSection) {
        let news = library.list(from: section.sources, including: section.includes)
        if news.fetchedAt != nil, news != results[section] {
            results[section] = news
        }
    }

    /// Picks up the stories of the shown category that were opened, also in the widgets.
    private func reloadReadStories() {
        history.reload(among: results[section]?.items ?? [])
    }

    private func refresh() async {
        // The widgets then download only the sources this category doesn't have.
        let now = Date()
        await load(section, requestedAt: now)
        WidgetReloader.refreshNow(requestedAt: now)
    }

    /// Shows the stored translations of the category's stories at once, then translates the others a few at a
    /// time, in the order the stories are shown, and stores them so the widgets don't translate them again.
    private func translateStories(of section: NewsSection) async {
        guard translatesStories, let current = results[section] else { return }
        let texts = current.cards(in: storyOrder).flatMap(\.item.translatableTexts)
        translations.merge(TranslationStore.shared.translations(for: texts)) { $1 }
        guard #available(macOS 26.4, *) else { return }
        let missing = texts.filter {
            translations[$0] == nil && TranslationText.needsTranslation($0, from: StoryTranslation.source)
        }
        guard !missing.isEmpty else { return }
        let translator = StoryTranslator.intoAppLanguage()
        for start in stride(from: 0, to: missing.count, by: 4) {
            let batch = await translator.translate(Array(missing[start..<min(start + 4, missing.count)]))
            withAnimation(.smooth) {
                translations.merge(batch) { $1 }
            }
            _ = try? TranslationStore.shared.save(batch)
            if Task.isCancelled { return }
        }
    }
}

/// The status bar's link to a newer release of TechNews.
private struct UpdateNotice: View {
    let release: UpdateChecker.Release
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            openURL(release.page)
        } label: {
            Label("Version \(release.version) is available · Download", systemImage: "arrow.down.circle.fill")
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
        .linkPointer()
    }
}

/// Today's date over the paper's name, like the top of a front page.
private struct Masthead: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Date.now, format: .dateTime.weekday(.wide).month(.wide).day())
                .font(.system(size: 11, weight: .bold))
                .textCase(.uppercase)
                .kerning(1.5)
                .foregroundStyle(.secondary)
            Text("Tech Headlines")
                .font(.system(size: 36, weight: .black, design: .serif))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private extension NewsList {
    /// The stories as cards in `order`, showing the translations in `translations`. Each card keeps its index in
    /// the downloaded list.
    func cards(in order: StoryOrder, translations: [String: String] = [:]) -> [Card] {
        let indices = Dictionary(items.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        return order.arrange(items, topStoryIDs: topStoryIDs).map {
            Card(index: indices[$0.id] ?? 0, item: $0.translated(using: translations))
        }
    }
}

/// What the window translates: the stories of one download of a category, while translating is on.
private struct TranslationJob: Equatable {
    let section: NewsSection
    let fetchedAt: Date?
    let isOn: Bool
}

private struct Card: Identifiable {
    let index: Int
    let item: NewsItem

    var id: String { item.id }
}

extension View {
    /// Spins the refresh arrow while loading (macOS 15 and later; earlier versions pulse it).
    @ViewBuilder
    func spinning(_ isActive: Bool) -> some View {
        if #available(macOS 15.0, *) {
            symbolEffect(.rotate, isActive: isActive)
        } else {
            symbolEffect(.pulse, isActive: isActive)
        }
    }
}

#Preview {
    ContentView()
        .frame(width: 1100, height: 780)
}
