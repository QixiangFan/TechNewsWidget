import AppKit
import NewsKit
import ServiceManagement
import SwiftUI
import Translation

/// The Settings window (⌘,). Settings the widget follows are stored in the App Group (see `NewsSettings`),
/// and every change reloads the widgets.
struct SettingsView: View {
    @AppStorage(SettingsTab.key) private var tab = SettingsTab.general

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettings()
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsTab.general)
            ContentSettings()
                .tabItem { Label("Content", systemImage: "line.3.horizontal.decrease.circle") }
                .tag(SettingsTab.content)
            TopicSettings()
                .tabItem { Label("Topics", systemImage: "number") }
                .tag(SettingsTab.topics)
            StorageSettings()
                .tabItem { Label("Storage", systemImage: "internaldrive") }
                .tag(SettingsTab.storage)
        }
        .frame(width: 500)
    }
}

/// The tabs of the Settings window, which opens at the one used last.
enum SettingsTab: String {
    case general, content, topics, storage

    static let key = "settingsTab"

    /// Opens the Settings window at `tab`.
    static func open(_ tab: SettingsTab, with openSettings: OpenSettingsAction) {
        UserDefaults.standard.set(tab.rawValue, forKey: key)
        openSettings()
    }
}

// MARK: - General

private struct GeneralSettings: View {
    @AppStorage(NewsSettings.Key.appearance, store: AppGroup.defaults) private var appearance = AppearanceOption.system
    @AppStorage(NewsSettings.Key.refreshInterval, store: AppGroup.defaults) private var refreshInterval = RefreshInterval.standard

    var body: some View {
        Form {
            Section {
                LookPicker()
                    .padding(.vertical, 4)
            } header: {
                Text("Look")
            } footer: {
                Text("Applies to the TechNews window and the widgets.")
                    .settingsFooter()
            }
            Section {
                LoginItemToggle()
                Picker("Appearance", selection: $appearance) {
                    ForEach(AppearanceOption.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
            }
            Section {
                Picker("Refresh news every", selection: $refreshInterval) {
                    ForEach(RefreshInterval.allCases) { interval in
                        Text(interval.title).tag(interval)
                    }
                }
                WidgetUpdateRow()
            } header: {
                Text("Updates")
            } footer: {
                Text("Applies to the widgets and the TechNews window. To save energy, macOS may update widgets a little later.")
                    .settingsFooter()
            }
            AboutSection()
        }
        .formStyle(.grouped)
        .onChange(of: appearance) { appearance.apply() }
        .onChange(of: refreshInterval) { WidgetReloader.reloadSoon() }
    }
}

/// "Open at login", in step with the login items in System Settings, where it can also be turned off.
private struct LoginItemToggle: View {
    @State private var status = SMAppService.mainApp.status
    @State private var failure: String?

    var body: some View {
        Toggle(isOn: Binding(get: { status == .enabled || status == .requiresApproval }, set: setOpensAtLogin)) {
            Text("Open at login")
            Text("The widgets keep updating even when TechNews isn't open.")
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            status = SMAppService.mainApp.status
        }
        if status == .requiresApproval {
            LabeledContent {
                Button("Open Login Items…") {
                    SMAppService.openSystemSettingsLoginItems()
                }
            } label: {
                Text("Needs your approval")
                Text("Allow TechNews in Login Items in System Settings.")
            }
        }
        if let failure {
            Text(failure)
                .foregroundStyle(.red)
        }
    }

    private func setOpensAtLogin(_ opensAtLogin: Bool) {
        do {
            if opensAtLogin {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            failure = nil
        } catch {
            failure = error.localizedDescription
        }
        status = SMAppService.mainApp.status
    }
}

/// The version, the check for a newer release (see `UpdateChecker`) and the project's page. A newer release can be
/// downloaded, or installed with the Terminal command of `UpdateChecker.updateCommand`.
private struct AboutSection: View {
    @AppStorage(NewsSettings.Key.checksForUpdates, store: AppGroup.defaults) private var checksForUpdates = true
    /// Set once the update command is on the pasteboard.
    @State private var copiedCommand = false
    private let checker = UpdateChecker.shared

    var body: some View {
        Section {
            LabeledContent("Version", value: "\(UpdateChecker.version) (\(UpdateChecker.build))")
            Toggle(isOn: $checksForUpdates) {
                Text("Check for new versions automatically")
                Text("Once a day, TechNews asks GitHub for its latest release. Nothing about you is sent.")
            }
            LabeledContent {
                switch checker.status {
                case .checking:
                    ProgressView()
                        .controlSize(.small)
                case let .available(release):
                    HStack(spacing: 10) {
                        Button("Copy Update Command", action: copyUpdateCommand)
                        Link("Download", destination: release.page)
                    }
                default:
                    Button("Check Now") {
                        Task { await checker.check() }
                    }
                }
            } label: {
                checkResult
            }
            LabeledContent("Source code") {
                Link("GitHub", destination: UpdateChecker.repository)
            }
        } header: {
            Text("About")
        }
    }

    @ViewBuilder
    private var checkResult: some View {
        switch checker.status {
        case .idle:
            Text("Look for a new version")
        case .checking:
            Text("Checking…")
        case .upToDate:
            Text("TechNews is up to date")
        case let .available(release):
            Text("TechNews \(release.version) is available")
            if copiedCommand {
                Text("Copied. Paste it into Terminal and press Return.")
            } else {
                Text("Download it, or update from Terminal with one command, which skips the security prompt.")
            }
        case .failed:
            Text("Couldn't reach GitHub. Try again later.")
        }
    }

    private func copyUpdateCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(UpdateChecker.updateCommand, forType: .string)
        copiedCommand = true
    }
}

/// When the widgets last downloaded headlines, and a button that makes them download now.
private struct WidgetUpdateRow: View {
    @State private var lastSaved = NewsCache.shared.usage().lastSaved
    /// Set while waiting for the widgets, which download in their own process.
    @State private var requestedAt: Date?

    var body: some View {
        LabeledContent("Widgets last updated") {
            HStack(spacing: 10) {
                if let lastSaved {
                    Text(lastSaved, format: .relative(presentation: .named))
                } else {
                    Text("Never")
                }
                if requestedAt != nil {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Button("Update Now") {
                        requestedAt = .now
                        WidgetReloader.refreshNow()
                    }
                }
            }
        }
        .task {
            while !Task.isCancelled {
                lastSaved = NewsCache.shared.usage().lastSaved
                if let requestedAt,
                   lastSaved ?? .distantPast > requestedAt || Date.now.timeIntervalSince(requestedAt) > 30 {
                    self.requestedAt = nil
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

/// The look of the app's windows, title bars included. Widgets follow the system.
enum AppearanceOption: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    static var saved: AppearanceOption {
        AppGroup.defaults.string(forKey: NewsSettings.Key.appearance).flatMap(Self.init) ?? .system
    }

    func apply() {
        NSApp.appearance = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

extension RefreshInterval {
    /// "30 minutes", "2 hours", in the user's language.
    var title: String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .wide))
    }
}

extension StoryOrder {
    var title: LocalizedStringResource {
        switch self {
        case .topStoriesFirst: "Top Stories First"
        case .bySource: "By Source"
        }
    }
}

// MARK: - Content

/// The outlet's monogram, in place of its logo.
private struct MonogramTile: View {
    let sourceID: String

    var body: some View {
        Text(SourceStyle.monogram(for: sourceID))
            .font(.system(size: 9, weight: .semibold))
            .foregroundStyle(.secondary)
            .frame(width: 22, height: 22)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.primary.opacity(0.07)))
            .accessibilityHidden(true)
    }
}

/// When a source was last downloaded, or since when it hasn't answered.
private struct SourceStatus: View {
    let news: SourceNews?

    var body: some View {
        if let failingSince = news?.failingSince {
            Label("No answer since \(Self.time(failingSince))", systemImage: "exclamationmark.triangle.fill")
                .labelStyle(.titleAndIcon)
                .foregroundStyle(.orange)
        } else if let fetchedAt = news?.fetchedAt {
            Text("Updated \(Self.time(fetchedAt))")
        } else {
            Text("Not checked yet")
        }
    }

    /// "12:42 PM", or "yesterday at 7:50 PM" for another day.
    private static func time(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        formatter.formattingContext = .middleOfSentence
        return formatter.string(from: date)
    }
}

private struct ContentSettings: View {
    @AppStorage(NewsSettings.Key.hiddenSources, store: AppGroup.defaults) private var hiddenSources = ""
    @AppStorage(NewsSettings.Key.mutedWords, store: AppGroup.defaults) private var mutedWords = ""
    @AppStorage(NewsSettings.Key.storyOrder, store: AppGroup.defaults) private var storyOrder = StoryOrder.standard
    @AppStorage(NewsSettings.Key.dimsReadStories, store: AppGroup.defaults) private var dimsReadStories = true
    /// The cached news of each source, for `SourceStatus`.
    @State private var news = Self.cachedNews()

    var body: some View {
        Form {
            Section {
                TranslationRows()
            } header: {
                Text("Translation")
            } footer: {
                Text("Titles and summaries are translated on this Mac by Apple's translation models, and nothing is sent anywhere. The TechNews window shows each original title under its translation. Machine translation can get names and nuance wrong. Applies to the widgets and the TechNews window.")
                    .settingsFooter()
            }
            Section {
                Picker("Story order", selection: $storyOrder) {
                    ForEach(StoryOrder.allCases) { order in
                        Text(order.title).tag(order)
                    }
                }
            } header: {
                Text("Order")
            } footer: {
                Text("Top Stories First puts the stories that several outlets report on the first page. Applies to the widgets and the TechNews window.")
                    .settingsFooter()
            }
            Section {
                Toggle("Dim stories you've read", isOn: $dimsReadStories)
            } header: {
                Text("Reading")
            } footer: {
                Text("Stories you open in the widgets or the TechNews window turn gray. Which ones you opened is kept on this Mac only and deleted after 3 days.")
                    .settingsFooter()
            }
            Section {
                ForEach(NewsSource.all, id: \.id) { source in
                    Toggle(isOn: isShown(source)) {
                        Label {
                            Text(source.name)
                            SourceStatus(news: news[source.id])
                        } icon: {
                            MonogramTile(sourceID: source.id)
                        }
                    }
                }
            } header: {
                Text("Widget Sources")
            } footer: {
                Text("Widgets show headlines from the sources that are on. The TechNews window always shows every source. A source that doesn't answer is asked again after 15 minutes, then less and less often.")
                    .settingsFooter()
            }
            Section {
                WordsEditor(words: Binding(get: { NewsSettings.lines(mutedWords) }, set: { mutedWords = $0.joined(separator: "\n") }),
                            label: "Muted word", prompt: "Add words, e.g. crypto, 手机")
            } header: {
                Text("Muted Words")
            } footer: {
                Text("Stories whose title or summary mentions one of these words are hidden in the widgets and in the TechNews window. English words match whole words, so “AI” doesn't hide “said”.")
                    .settingsFooter()
            }
        }
        .formStyle(.grouped)
        .onChange(of: hiddenSources) { WidgetReloader.reloadSoon() }
        .onChange(of: mutedWords) { WidgetReloader.reloadSoon() }
        .onChange(of: storyOrder) { WidgetReloader.reloadSoon() }
        .onChange(of: dimsReadStories) {
            if !dimsReadStories {
                ReadingHistory.shared.removeAll()
            }
            WidgetReloader.reloadSoon()
        }
        .task {
            // The widgets download in their own process.
            while !Task.isCancelled {
                news = Self.cachedNews()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    private static func cachedNews() -> [String: SourceNews] {
        NewsSource.all.reduce(into: [:]) { $0[$1.id] = NewsCache.shared.load($1.id) }
    }

    private func isShown(_ source: NewsSource) -> Binding<Bool> {
        Binding {
            !NewsSettings.lines(hiddenSources).contains(source.id)
        } set: { isShown in
            var hidden = Set(NewsSettings.lines(hiddenSources))
            if isShown {
                hidden.remove(source.id)
            } else {
                hidden.insert(source.id)
            }
            // In the sources' usual order, so the stored value doesn't depend on the order of the clicks.
            hiddenSources = NewsSource.all.map(\.id).filter(hidden.contains).joined(separator: "\n")
        }
    }
}

/// The switch for translating stories, with whether this Mac can translate them, and a way to download the
/// languages when they are missing. Turning it off also deletes the stored translations.
private struct TranslationRows: View {
    @AppStorage(NewsSettings.Key.translatesStories, store: AppGroup.defaults) private var translatesStories = true
    /// Nil while it is being checked.
    @State private var availability: TranslationAvailability?

    var body: some View {
        Toggle(isOn: Binding(get: { translatesStories && availability?.canTranslate != false },
                             set: { translatesStories = $0 })) {
            if StoryTranslation.target.languageCode == .chinese {
                Text("Translate English stories into Chinese")
            } else {
                Text("Translate Chinese stories into English")
            }
            if let availability {
                Text(availability.explanation)
            }
        }
        .disabled(availability?.canTranslate == false)
        .task {
            availability = await TranslationAvailability.check()
        }
        .onChange(of: translatesStories) {
            if !translatesStories {
                TranslationStore.shared.removeAll()
            }
            WidgetReloader.reloadSoon()
        }
        if availability == .needsDownload {
            if #available(macOS 26.4, *) {
                LabeledContent {
                    LanguageDownloadButton {
                        availability = await TranslationAvailability.check()
                        WidgetReloader.reloadSoon()
                    }
                } label: {
                    Text("Download the languages")
                    Text("macOS asks before it downloads them.")
                }
            }
        }
    }
}

/// Asks macOS to download the translation languages; macOS shows its own prompt and progress.
@available(macOS 26.4, *)
private struct LanguageDownloadButton: View {
    let finished: () async -> Void
    @State private var configuration: TranslationSession.Configuration?

    var body: some View {
        Button("Download…") {
            if configuration == nil {
                configuration = TranslationSession.Configuration(source: StoryTranslation.source,
                                                                 target: StoryTranslation.target,
                                                                 preferredStrategy: .highFidelity)
            } else {
                configuration?.invalidate()
            }
        }
        .translationTask(configuration) { session in
            try? await session.prepareTranslation()
            await finished()
        }
    }
}

/// Words as tags with a remove button, and a field that adds more: the muted words, or those of a topic.
struct WordsEditor: View {
    @Binding var words: [String]
    let label: LocalizedStringKey
    let prompt: LocalizedStringKey
    @State private var draft = ""

    var body: some View {
        if !words.isEmpty {
            FlowLayout(spacing: 6) {
                ForEach(words, id: \.self) { word in
                    WordTag(word: word) { remove(word) }
                }
            }
            .padding(.vertical, 3)
        }
        HStack {
            TextField(label, text: $draft, prompt: Text(prompt))
                .labelsHidden()
                .onSubmit(add)
            Button("Add", action: add)
                .disabled(Self.words(in: draft).isEmpty)
        }
    }

    /// Adds every comma-separated word in the field that isn't there yet.
    private func add() {
        var words = words
        for word in Self.words(in: draft) where !words.contains(where: { $0.caseInsensitiveCompare(word) == .orderedSame }) {
            words.append(word)
        }
        withAnimation(.snappy) {
            self.words = words
        }
        draft = ""
    }

    private func remove(_ word: String) {
        withAnimation(.snappy) {
            words.removeAll { $0 == word }
        }
    }

    private static func words(in text: String) -> [String] {
        text.components(separatedBy: CharacterSet(charactersIn: ",，、;；\n"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

private struct WordTag: View {
    let word: String
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text(word)
                .lineLimit(1)
            Button(action: remove) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Remove \(word)"))
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.leading, 9)
        .padding(.trailing, 5)
        .padding(.vertical, 4)
        .background(Capsule().fill(.quaternary))
        .transition(.scale(scale: 0.8).combined(with: .opacity))
    }
}

/// Places its subviews in rows from left to right, starting a new row when one is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(of: subviews, width: proposal.width ?? .infinity)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(of: subviews, width: bounds.width)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(of subviews: Subviews, width: CGFloat) -> [CGRect] {
        var frames: [CGRect] = []
        var origin = CGPoint.zero
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if origin.x > 0, origin.x + size.width > width {
                origin = CGPoint(x: 0, y: origin.y + rowHeight + spacing)
                rowHeight = 0
            }
            frames.append(CGRect(origin: origin, size: size))
            origin.x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return frames
    }
}

// MARK: - Storage

private struct StorageSettings: View {
    @State private var usage = NewsCache.shared.usage()
    @State private var clearFailed = false

    var body: some View {
        Form {
            Section {
                LabeledContent("Headlines", value: Self.bytes(usage.headlineBytes))
                LabeledContent {
                    Text(Self.bytes(usage.thumbnailBytes))
                } label: {
                    Text("Pictures")
                    Text("\(usage.thumbnailCount) thumbnails")
                }
                LabeledContent("Translations", value: Self.bytes(usage.translationBytes))
                LabeledContent("Read stories", value: Self.bytes(usage.readBytes))
                LabeledContent("Total") {
                    Text(Self.bytes(usage.totalBytes))
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                }
            } header: {
                Text("Widget Cache")
            } footer: {
                Text("The widgets keep the latest headlines, their translations and small pictures so they can show news right away. The cache stays under about 10 MB and deletes anything older than 3 days by itself.")
                    .settingsFooter()
            }
            Section {
                LabeledContent {
                    Button("Clear", action: clear)
                        .disabled(usage.totalBytes == 0)
                } label: {
                    Text("Clear the widget cache")
                    Text("The widgets then download fresh headlines and pictures, translate them again and forget which stories you read. Read Later stays as it is.")
                }
                if clearFailed {
                    Text("Some files couldn't be deleted. Try again in a moment.")
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .task {
            // The widgets write to the cache from their own process.
            while !Task.isCancelled {
                usage = NewsCache.shared.usage()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private func clear() {
        clearFailed = !NewsCache.shared.removeAll()
        ReadingHistory.shared.removeAll()
        withAnimation {
            usage = NewsCache.shared.usage()
        }
        WidgetReloader.reloadSoon()
    }

    private static func bytes(_ count: Int) -> String {
        Int64(count).formatted(.byteCount(style: .file, spellsOutZero: false))
    }
}

// MARK: - Pieces

extension View {
    /// Explanations under a section: small, gray and left-aligned (footers are right-aligned for buttons),
    /// wrapping instead of widening the window.
    func settingsFooter() -> some View {
        font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
    }
}
