import Foundation
import Testing
@testable import NewsKit

private let english = Locale.Language(identifier: "en")
private let chinese = Locale.Language(identifier: "zh-Hans")

private func names(in text: String) -> [String] {
    TranslationText.productNames(in: text).map { String(text[$0]) }
}

private func temporaryDirectory() -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("NewsKitTests-\(UUID().uuidString)", isDirectory: true)
}

// The examples come from real headlines and from what the Apple Intelligence translation model made of them.

@Suite struct TranslationTextTests {
    @Test func translatesEnglishIntoChinese() {
        #expect(TranslationText.needsTranslation("Why the Bronze Age Collapsed", from: english))
        #expect(TranslationText.needsTranslation("Gemini 4 Argon", from: english))
        // Looks Finnish to the language recognizer, but isn't sure enough to count as another language.
        #expect(TranslationText.needsTranslation("Ollama", from: english))
        #expect(!TranslationText.needsTranslation("苹果发布AI新功能", from: english))
        #expect(!TranslationText.needsTranslation("Una biblioteca de JavaScript para gráficos", from: english))
        #expect(!TranslationText.needsTranslation("+1,234★ · 2026", from: english))
        #expect(!TranslationText.needsTranslation("", from: english))
    }

    @Test func translatesChineseIntoEnglish() {
        #expect(TranslationText.needsTranslation("苹果发布AI新功能", from: chinese))
        #expect(!TranslationText.needsTranslation("Why the Bronze Age Collapsed", from: chinese))
        #expect(!TranslationText.needsTranslation("ゲームの新しいエンジン", from: chinese))
    }

    /// Chinese shares 、。「」《》 with Japanese; they don't make a Chinese text Japanese, nor an English one Chinese.
    @Test func ignoresPunctuationSharedWithJapanese() {
        #expect(TranslationText.needsTranslation("苹果：Siri AI 将支持 Apple TV 4K 第二代、第三代", from: chinese))
        #expect(TranslationText.needsTranslation("苹果今天宣布推出第四代 Apple TV 4K。", from: chinese))
        #expect(TranslationText.needsTranslation("《黑神话》续作「钟馗」公布", from: chinese))
        #expect(!TranslationText.needsTranslation("ソニー「PS6」発表", from: chinese))
        #expect(TranslationText.needsTranslation("Apple TV 4K、the new one", from: english))
    }

    @Test func keepsHackerNewsLabels() {
        let split = TranslationText.splitPostType("Show HN: I built a tiny SQLite clone in Rust")
        #expect(split?.label == "Show HN")
        #expect(split?.rest == "I built a tiny SQLite clone in Rust")
        #expect(TranslationText.splitPostType("Ask HN：How do you back up your photos?")?.label == "Ask HN")
        #expect(TranslationText.splitPostType("Showing HN data in a terminal") == nil)
        #expect(TranslationText.splitPostType("Show HN: ") == nil)
        #expect(TranslationText.joinPostType("Show HN", "我用Rust写了一个小型SQLite", target: chinese)
            == "Show HN：我用Rust写了一个小型SQLite")
        #expect(TranslationText.joinPostType("Ask HN", "How do you back up?", target: english) == "Ask HN: How do you back up?")
    }

    @Test func findsProductNamesWithVersions() {
        #expect(names(in: "Gemini 4 Argon") == ["Gemini 4 Argon"])
        #expect(names(in: "Samsung Galaxy S26 Ultra hands-on: a bigger battery at last") == ["Galaxy S26 Ultra"])
        #expect(names(in: "Meta's Llama 4 Scout runs on a single GPU") == ["Llama 4 Scout"])
        #expect(names(in: "Apple's iPhone 17 Pro Max review") == ["iPhone 17 Pro Max"])
        #expect(names(in: "Rust 1.90 is out.") == ["Rust 1.90"])
    }

    @Test func leavesCountsDatesAndMoneyAlone() {
        #expect(names(in: "The Top 10 Moments of 2025").isEmpty)
        #expect(names(in: "Apple Cuts 100 Jobs").isEmpty)
        #expect(names(in: "Photon raises $4.5M to replace apps with agents").isEmpty)
        #expect(names(in: "Expected in October 2026").isEmpty)
        #expect(names(in: "Summer 2025 Update").isEmpty)
        #expect(names(in: "Chapter 3 Notes").isEmpty)
        #expect(names(in: "Windows 11 will let you uninstall Edge").isEmpty)
    }

    @Test func noticesProductNamesLostInTranslation() {
        let lost = "Gemini 4 Argon"
        #expect(TranslationText.names(in: lost, missingFrom: "双子座4氩").map { String(lost[$0]) } == [lost])
        #expect(TranslationText.names(in: "Meta's Llama 4 Scout runs on a single GPU",
                                             missingFrom: "Meta的Llama 4 Scout在单个GPU上运行").isEmpty)
    }

    @Test func dropsTheWordASummaryWasCutIn() {
        #expect(TranslationText.droppingCutWord("Amazon is already offering discounts on its o…")
            == "Amazon is already offering discounts on its…")
        #expect(TranslationText.droppingCutWord("A complete sentence.") == "A complete sentence.")
        #expect(TranslationText.droppingCutWord("Cut…") == "Cut…")
    }

    @Test func polishesChineseTranslations() {
        // Chinese tech media write "AI", and headlines end without a full stop.
        #expect(TranslationText.polish("英伟达的H200出口禁令正在重塑人工智能芯片市场。",
                                       source: "Nvidia's H200 export ban is reshaping the AI chip market", target: chinese)
            == "英伟达的H200出口禁令正在重塑AI芯片市场")
        // A sentence keeps its full stop.
        #expect(TranslationText.polish("这款紧凑的蓝牙遥控器让读者翻页。",
                                       source: "The compact Bluetooth remote lets readers turn pages.", target: chinese)
            == "这款紧凑的蓝牙遥控器让读者翻页。")
        // A summary cut short keeps its ellipsis.
        #expect(TranslationText.polish(" 纽约市居民现在可以提交投诉。", source: "New York City residents can now submit…",
                                       target: chinese)
            == "纽约市居民现在可以提交投诉…")
        #expect(TranslationText.polish("为什么LLM在算术方面有困难？", source: "Why do LLMs struggle with arithmetic?",
                                       target: chinese)
            == "为什么LLM在算术方面有困难？")
    }

    @Test func polishesEnglishTranslations() {
        #expect(TranslationText.polish("Apple releases new AI features.", source: "苹果发布AI新功能", target: english)
            == "Apple releases new AI features")
        #expect(TranslationText.polish("人工智能 is kept in English", source: "x", target: english) == "人工智能 is kept in English")
    }
}

@Suite struct TranslationStoreTests {
    @Test func returnsSavedTranslationsByOriginalText() throws {
        let store = TranslationStore(directory: temporaryDirectory(), language: chinese)
        try store.save(["Why the Bronze Age Collapsed": "青铜时代为何崩溃"])
        #expect(store.translations(for: ["Why the Bronze Age Collapsed", "Something else"])
            == ["Why the Bronze Age Collapsed": "青铜时代为何崩溃"])
    }

    @Test func keepsOneFilePerLanguageWithoutTheOriginals() throws {
        let directory = temporaryDirectory()
        try TranslationStore(directory: directory, language: chinese).save(["Hello world": "你好世界"])
        try TranslationStore(directory: directory, language: english).save(["你好世界": "Hello world"])
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
        #expect(files == ["translations-en.json", "translations-zh.json"])
        let saved = try String(contentsOf: directory.appendingPathComponent("translations-zh.json"), encoding: .utf8)
        #expect(saved.contains("你好世界"))
        #expect(!saved.contains("Hello world"))
        #expect(TranslationStore(directory: directory, language: english).translations(for: ["Hello world"]).isEmpty)
    }

    @Test func dropsTranslationsNoListShowedForThreeDays() throws {
        let store = TranslationStore(directory: temporaryDirectory(), language: chinese)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        try store.save(["Old story": "旧新闻", "Shown story": "常看的新闻"], now: start)
        try store.save([:], shownTexts: ["Shown story"], now: start.addingTimeInterval(2 * 24 * 3600))
        try store.save(["New story": "新新闻"], now: start.addingTimeInterval(3 * 24 * 3600 + 60))
        #expect(store.translations(for: ["Old story", "Shown story", "New story"])
            == ["Shown story": "常看的新闻", "New story": "新新闻"])
    }

    @Test func staysUnderItsCapByDroppingTheLeastRecentlyUsed() throws {
        let store = TranslationStore(directory: temporaryDirectory(), language: chinese)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let translation = String(repeating: "翻译", count: 100)
        var bytes = 0
        for batch in 0..<10 {
            let translations = Dictionary(uniqueKeysWithValues: (0..<20).map { ("Story \(batch)-\($0)", translation) })
            bytes = try store.save(translations, now: start.addingTimeInterval(Double(batch) * 60))
        }
        #expect(bytes <= CacheLimits.maxTranslationBytes)
        #expect(store.translations(for: (0..<20).map { "Story 9-\($0)" }).count == 20)
        #expect(store.translations(for: ["Story 0-0"]).isEmpty)
    }

    @Test func removesItsFile() throws {
        let store = TranslationStore(directory: temporaryDirectory(), language: chinese)
        try store.save(["Hello": "你好"])
        #expect(store.removeAll())
        #expect(store.translations(for: ["Hello"]).isEmpty)
        #expect(store.removeAll())
    }

    @Test func countsTowardsTheCacheUsage() throws {
        let directory = temporaryDirectory()
        let bytes = try TranslationStore(directory: directory, language: chinese).save(["Hello": "你好"])
        let usage = NewsCache(directory: directory).usage()
        #expect(usage.translationBytes == bytes)
        #expect(usage.totalBytes == bytes)
    }
}

@Suite struct TranslatedStoryTests {
    private let translations = [
        "Why the Bronze Age Collapsed": "青铜时代为何崩溃",
        "A look at the end of an era.": "回顾一个时代的终结。",
        "A fast, minimal terminal emulator": "一个快速、极简的终端模拟器",
        "ollama/ollama": "奥拉玛",
        "Ollama": "Ollama",
    ]

    private func story(_ title: String, source: String = "hn", summary: String? = nil) -> NewsItem {
        NewsItem(title: title, url: URL(string: "https://example.com/\(title.count)")!, sourceID: source, summary: summary)
    }

    @Test func showsTheTranslationAndKeepsTheOriginal() {
        let item = story("Why the Bronze Age Collapsed", summary: "A look at the end of an era.")
        let translated = item.translated(using: translations)
        #expect(translated.title == "青铜时代为何崩溃")
        #expect(translated.summary == "回顾一个时代的终结。")
        #expect(translated.original == NewsItem.Original(title: "Why the Bronze Age Collapsed",
                                                         summary: "A look at the end of an era."))
        #expect(translated.id == item.id)
        #expect(translated.untranslated == item)
        // Translating twice changes nothing.
        #expect(translated.translated(using: ["青铜时代为何崩溃": "x"]) == translated)
    }

    @Test func leavesGitHubRepositoryNamesAlone() {
        let repository = story("ollama/ollama", source: "github", summary: "A fast, minimal terminal emulator")
        #expect(repository.translatableTexts == ["A fast, minimal terminal emulator"])
        let translated = repository.translated(using: translations)
        #expect(translated.title == "ollama/ollama")
        #expect(translated.summary == "一个快速、极简的终端模拟器")
    }

    @Test func ignoresTranslationsThatRepeatTheOriginal() {
        #expect(story("Ollama").translated(using: translations).original == nil)
    }

    @Test func mutedWordsMatchEitherLanguage() {
        let item = story("Crypto exchange collapses").translated(using: ["Crypto exchange collapses": "加密货币交易所倒闭"])
        #expect(item.mentions(anyOf: ["加密货币"]))
        #expect(item.mentions(anyOf: ["crypto"]))
    }

    @Test func cachesStoriesAsDownloaded() throws {
        let item = story("Why the Bronze Age Collapsed").translated(using: translations)
        let data = try NewsCache.encode(SourceNews(checkedAt: Date(), fetchedAt: Date(), items: [item]))
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(json.contains("Why the Bronze Age Collapsed"))
        #expect(!json.contains("青铜时代为何崩溃"))
    }

    @Test(arguments: [
        // From the real feeds.
        ("Friend’s AI pendant now does errands — for a whopping $999 a month", ["Friend"]),
        ("Cognition brings its AI coding agent Devin to iPhone and iPad", ["Cognition"]),
        ("Have your Muse talk to my Muse, and we’ll get something on the calendar", ["Muse", "Muse"]),
        ("Undocumented Hacker News Features", ["Hacker News"]),
        ("Slate starts truck production, says deliveries will start in 2026", ["Slate"]),
        ("I spent a week with the new phone from Nothing", ["Nothing"]),
        // Ordinary words, also where titles capitalize everything.
        ("A friend in need", []), ("Nothing beats a good keyboard", []), ("Switch to a password manager today", []),
        ("How to Find a Friend in a Big City", []), ("Signal processing for beginners", []), ("The Lord of the Rings turns 25", []),
        ("Google blames ‘editorial lapse’ for deleted blog post on AI search", []),
    ])
    func findsCompanyNamesThatAreWords(_ title: String, _ names: [String]) {
        #expect(TranslationText.companyNames(in: title).map { String(title[$0]) } == names)
    }

    @Test func asksAgainOnlyForNamesThatWereLost() {
        let title = "Friend’s AI pendant is now $999 per month"
        #expect(TranslationText.names(in: title, missingFrom: "朋友的AI吊坠现在每月999美元").map { String(title[$0]) } == ["Friend"])
        #expect(TranslationText.names(in: title, missingFrom: "Friend的AI吊坠现在每月999美元").isEmpty)
        // A product name already covers its company.
        let product = "Google says Gemini 4 Argon is here for everyone"
        #expect(TranslationText.names(in: product, missingFrom: "谷歌表示双子座4氩来了").map { String(product[$0]) } == ["Gemini 4 Argon"])
    }
}
