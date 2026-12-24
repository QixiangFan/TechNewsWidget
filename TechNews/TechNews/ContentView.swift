import AppKit
import NewsKit
import SwiftUI

/// Main window: today's digest, the stories saved for later, a category or one of the user's topics, in the look chosen in Settings (`ColorWindow`
/// or `MosaicWindow`). Refresh also reloads the widgets.
/// The most important stories come first unless Settings ask for one source after another.
/// Stories that mention a muted word are left out. The window shares its news with the widgets
/// (see `NewsLibrary`) and downloads headlines again once they are older than the refresh interval chosen in Settings.
/// Stories in the other language show their translation, with the original title under it
/// (see `StoryTranslation`). Stories opened here or in a widget are dimmed (see `ReadingHistory`). The first time
/// TechNews opens, the welcome sheet explains how to add a widget, and `StatusLine` points to a newer release when
/// `UpdateChecker` finds one.
struct ContentView: View {
    @AppStorage(NewsSettings.Key.look, store: AppGroup.defaults) private var look = Look.standard
    @AppStorage(NewsSettings.Key.mutedWords, store: AppGroup.defaults) private var mutedWords = ""
    @AppStorage(NewsSettings.Key.refreshInterval, store: AppGroup.defaults) private var refreshInterval = RefreshInterval.standard
    @AppStorage(NewsSettings.Key.storyOrder, store: AppGroup.defaults) private var storyOrder = StoryOrder.standard
    @AppStorage(NewsSettings.Key.translatesStories, store: AppGroup.defaults) private var translatesStories = true
    @AppStorage(WelcomeView.shownKey) private var welcomeShown = false
    @AppStorage(NewsSettings.Key.topics, store: AppGroup.defaults) private var storedTopics = ""
    /// `WindowPage.id` of the page shown.
    @State private var selectedID = WindowPage.section(.category(.all)).id
    @State private var results: [NewsSection: NewsList] = [:]
    @State private var loadingSection: NewsSection?
    /// Translations of the stories shown so far, keyed by original text.
    @State private var translations: [String: String] = [:]
    @State private var topicCounts: [String: Int] = [:]
    /// See `ColorWindow`.
    @State private var isAtTop = true

    private let library = NewsLibrary.shared
    private let history = ReadingHistory.shared
    private let saved = SavedStories.shared

    private var pages: [WindowPage] {
        [.digest, .saved] + NewsCategory.allCases.map { .section(.category($0)) }
            + NewsTopic.decode(storedTopics).map { .section(.topic($0)) }
    }

    /// Everything after the topic shown was deleted.
    private var page: WindowPage {
        pages.first { $0.id == selectedID } ?? .section(.category(.all))
    }

    var body: some View {
        let page = page
        Group {
            switch look {
            case .color: ColorWindow(model: model, isAtTop: $isAtTop)
            case .mosaic: MosaicWindow(model: model)
            }
        }
        .toolbar {
            if look == .color, #available(macOS 26.0, *) {
                // Keeps the buttons at the right, clear of the tabs.
                ToolbarSpacer(.flexible, placement: .primaryAction)
            }
            // Over the sidebar in the mosaic, so nothing covers the photos.
            plainItem(placement: look == .mosaic ? .navigation : .primaryAction) {
                RefreshButton(isLoading: loadingSection != nil) {
                    Task { await refresh() }
                }
            }
            if look == .color {
                plainItem(placement: .primaryAction) {
                    SettingsLink {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
            }
        }
        .toolbarBackground(.hidden, for: .windowToolbar)
        .toolbarColorScheme(look == .color && isAtTop ? .dark : nil, for: .windowToolbar)
        .frame(minWidth: 760, minHeight: 560)
        .sheet(isPresented: Binding(get: { !welcomeShown }, set: { welcomeShown = !$0 })) {
            WelcomeView()
        }
        .task(id: page) {
            history.reloadDigest()
            showCachedNews(of: page.section)
            await load(page)
            reloadReadStories()
        }
        .task(id: TranslationJob(page: page, fetchedAt: results[page.section]?.fetchedAt,
                                 pickedIDs: pickedItems(of: page)?.map(\.id), isOn: translatesStories)) {
            await translateStories(of: page)
        }
        .task {
            // Checked every minute rather than timed exactly, so the window also catches up after the Mac sleeps.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                if loadingSection == nil {
                    await load(self.page)
                }
                reloadReadStories()
            }
        }
        // The widgets mark the stories opened in them while TechNews is in the background.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            reloadReadStories()
        }
    }

    /// A toolbar button without the glass that macOS 26 puts under it, white while it is over the lead story's photo.
    @ToolbarContentBuilder
    private func plainItem(placement: ToolbarItemPlacement, @ViewBuilder button: () -> some View) -> some ToolbarContent {
        let isOnPhoto = look == .color && isAtTop
        let button = button().foregroundStyle(isOnPhoto ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
        if #available(macOS 26.0, *) {
            ToolbarItem(placement: placement) { button.buttonStyle(.plain).padding(.horizontal, 7) }
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: placement) { button }
        }
    }

    // MARK: Content

    private var model: WindowModel {
        var counts = topicCounts.mapValues { "\($0)" }
        if let digest = history.digestItems, !digest.isEmpty {
            counts[WindowPage.digest.id] = "\(history.digestReadIDs.count)/\(digest.count)"
        }
        if !saved.items.isEmpty {
            counts[WindowPage.saved.id] = "\(saved.items.count)"
        }
        return WindowModel(pages: pages, page: page, selection: $selectedID, content: content(of: page), counts: counts,
                           news: page == .saved ? nil : results[page.section])
    }

    /// The stories of a page that isn't put together from the latest news; nil for the others.
    private func pickedItems(of page: WindowPage) -> [NewsItem]? {
        switch page {
        case .digest: history.digestItems ?? []
        case .saved: saved.items
        case .section: nil
        }
    }

    /// The page's stories in their order, before translating; nil while there is nothing to show yet.
    private func items(of page: WindowPage) -> [NewsItem]? {
        if page == .saved { return saved.items }
        guard let news = results[page.section] else { return nil }
        if let picked = pickedItems(of: page) { return picked }
        return storyOrder.arrange(news.items, topStoryIDs: news.topStoryIDs)
    }

    private func content(of page: WindowPage) -> WindowModel.Content {
        guard let items = items(of: page), !(page == .digest && items.isEmpty && loadingSection != nil) else { return .loading }
        guard !items.isEmpty else {
            if page == .saved { return .nothing(.nothingSaved) }
            if case let .section(.topic(topic)) = page, results[page.section]?.fetchedAt != nil {
                return .nothing(.nothingOnTopic(topic))
            }
            return .nothing(.noNews)
        }
        // Each story keeps its index in the downloaded list, so ranks count muted stories too.
        let indices = Dictionary((results[page.section]?.items ?? []).enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        // Saving a story says more than a muted word.
        let words = page == .saved ? [] : NewsSettings.lines(mutedWords)
        let cards = items.enumerated().map { position, item in
            let index = indices[item.id] ?? position
            return Card(item: item.translated(using: translatesStories ? translations : [:]),
                        rank: page != .digest && page.section.showsRanks ? index + 1 : nil,
                        showsSource: page.section.mixesSources,
                        isRead: page == .digest ? history.digestReadIDs.contains(item.id) : history.isRead(item),
                        isSaved: page != .saved && saved.contains(item))
        }
        .filter { !$0.item.mentions(anyOf: words) }
        return cards.isEmpty ? .nothing(.allMuted) : .stories(cards)
    }

    // MARK: Loading

    /// Downloads the category's sources when they are due, or all of them when `requestedAt` says so, and shows
    /// what is there. The widgets show the same news, so they are told about a download.
    private func load(_ page: WindowPage, requestedAt: Date? = nil) async {
        let section = page.section
        let sources = section.sources
        // The digest needs news from today, however long the others may wait.
        let requestedAt = requestedAt ?? (page == .digest && history.digestItems == nil ? DailyDigest.day(of: .now).start : nil)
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
        history.reload(among: page == .saved ? saved.items : results[page.section]?.items ?? [])
        history.reloadDigest()
        countStories()
    }

    /// How many stories each topic has, for the sidebar.
    private func countStories() {
        let topics = NewsTopic.decode(storedTopics).map(NewsSection.topic)
        guard !topics.isEmpty else { return }
        topicCounts = Dictionary(uniqueKeysWithValues: topics.map {
            ($0.id, library.list(from: $0.sources, including: $0.includes).items.count)
        })
    }

    private func refresh() async {
        // The widgets then download only the sources this page doesn't have.
        let now = Date()
        await load(page, requestedAt: now)
        WidgetReloader.refreshNow(requestedAt: now)
    }

    /// Shows the stored translations of the page's stories at once, then translates the others a few at a
    /// time, in the order the stories are shown, and stores them so the widgets don't translate them again.
    private func translateStories(of page: WindowPage) async {
        guard translatesStories, let items = items(of: page) else { return }
        let texts = items.flatMap(\.translatableTexts)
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

/// What the window translates: the stories of one download, while translating is on.
private struct TranslationJob: Equatable {
    let page: WindowPage
    let fetchedAt: Date?
    /// Of the digest or the saved stories, which change without a download.
    let pickedIDs: [String]?
    let isOn: Bool
}

#Preview {
    ContentView()
        .frame(width: 1100, height: 780)
}
