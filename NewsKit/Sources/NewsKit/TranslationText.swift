import Foundation
import NaturalLanguage

/// The rules around machine translation of headlines and summaries: which texts to translate, and fixes for
/// the mistakes the translation models make in tech news. They are kept apart from the Translation framework
/// (see `StoryTranslator`) so they can be tested on any Mac.
public enum TranslationText {
    /// True when `text` is written in `language` and has something to translate. The sources write in English
    /// and Chinese only, so those are the two languages told apart. Chinese means Chinese characters without
    /// kana. English means Latin letters without Chinese characters or kana, unless the language recognizer is
    /// sure the text is in another language (a Spanish project description on GitHub, say); names that merely
    /// look foreign to it, such as "Ollama", still count as English.
    public static func needsTranslation(_ text: String, from language: Locale.Language) -> Bool {
        // `sc=` matches each character's own script. Without it, \p{Katakana} also matches punctuation that Chinese
        // shares with Japanese (、。「」《》), which made such Chinese stories look Japanese, and \p{Han} and
        // \p{Latin} both match the middle dot "·".
        let hasKana = text.range(of: #"[\p{sc=Hiragana}\p{sc=Katakana}]"#, options: .regularExpression) != nil
        let hasHan = text.range(of: #"\p{sc=Han}"#, options: .regularExpression) != nil
        if language.languageCode == .chinese {
            return hasHan && !hasKana
        }
        guard language.languageCode == .english, !hasHan, !hasKana,
              text.range(of: #"\p{sc=Latin}"#, options: .regularExpression) != nil else {
            return false
        }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let (guess, probability) = recognizer.languageHypotheses(withMaximum: 1).first else { return true }
        return guess == .english || probability < 0.9
    }

    // MARK: Hacker News labels

    /// Splits a Hacker News post type off a title ("Show HN: I built…" → "Show HN", "I built…"), so the label
    /// stays as readers of the site know it while the rest is translated. Nil when the title has none.
    public static func splitPostType(_ title: String) -> (label: String, rest: String)? {
        guard let match = title.range(of: #"^(Show|Ask|Tell|Launch) HN\s*[:：]\s*"#, options: .regularExpression),
              match.upperBound < title.endIndex else {
            return nil
        }
        let label = title[match].prefix { $0 != ":" && $0 != "：" }.trimmingCharacters(in: .whitespaces)
        return (label, String(title[match.upperBound...]))
    }

    /// Puts a label from `splitPostType(_:)` back in front of the translated rest, with a full-width colon in Chinese.
    public static func joinPostType(_ label: String, _ rest: String, target: Locale.Language) -> String {
        label + (target.languageCode == .chinese ? "：" : ": ") + rest
    }

    // MARK: Product names

    /// Product names with a version number, such as "Gemini 4 Argon", "Galaxy S26 Ultra" or "Rust 1.90",
    /// which the models sometimes translate word by word ("Gemini 4 Argon" became "双子座4氩"). Common words
    /// before a number ("Top 10", "Part 2", "October 2026"), plurals and verbs ending in s ("Cuts 100 Jobs",
    /// "Windows 11", which the models keep anyway) and years don't count. At most two capitalized words
    /// after the number are taken as part of the name ("Pro Max").
    public static func productNames(in text: String) -> [Range<String.Index>] {
        productNamePattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let nameRange = Range(match.range(at: 1), in: text),
                  let versionRange = Range(match.range(at: 2), in: text) else {
                return nil
            }
            let name = text[nameRange]
            let version = text[versionRange]
            guard !name.hasSuffix("s"), !commonWordsBeforeNumbers.contains(name.lowercased()) else { return nil }
            if version.count == 4, let year = Int(version), (1900...2100).contains(year) { return nil }
            // The capitalized words after the version, while they don't look like a plural ("10 Moments").
            var end = versionRange.upperBound
            if let tailRange = Range(match.range(at: 3), in: text) {
                var cursor = tailRange.lowerBound
                for word in text[tailRange].split(separator: " ").prefix(2) {
                    guard !word.hasSuffix("s") else { break }
                    let wordRange = text.range(of: word, range: cursor..<tailRange.upperBound)!
                    end = wordRange.upperBound
                    cursor = wordRange.upperBound
                }
            }
            return nameRange.lowerBound..<end
        }
    }

    // MARK: Company names

    /// Names of companies and products that are ordinary words too ("Friend’s AI pendant" became "朋友的AI吊坠"),
    /// where the text uses them as names. They come from the list `namesThatAreWords`, because the models get most other
    /// names right, often with their Chinese name (谷歌, 星舰), and those should stay translated. A word in the list
    /// counts as a name when it is capitalized in the middle of a sentence, or starts one and is followed by "’s" or by
    /// what looks like a verb ("Cognition brings"). In Titles Written Like This a capital says nothing, so only the
    /// start of a sentence counts there.
    public static func companyNames(in text: String) -> [Range<String.Index>] {
        let capitalsMeanNames = isSentenceCase(text)
        return companyNamePattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            let name = String(text[range])
            if name.contains(" ") { return range }
            let before = text[..<range.lowerBound].last { !$0.isWhitespace && !"\"'“‘(".contains($0) }
            let startsSentence = before.map { ".!?:;|—–…".contains($0) } ?? true
            guard startsSentence else { return capitalsMeanNames ? range : nil }
            guard !namesNeverFirst.contains(name) else { return nil }
            return text[range.upperBound...].range(of: verbOrPossessive, options: .regularExpression) != nil ? range : nil
        }
    }

    /// The product and company names of `source` that are missing from `translation`, such as "Gemini 4 Argon" from
    /// "双子座4氩". `StoryTranslator` translates those again with the names marked to stay as they are; marking them
    /// every time would cost grammar ("在单个GPU上运行" lost its "在") and break amounts of money.
    public static func names(in source: String, missingFrom translation: String) -> [Range<String.Index>] {
        let products = productNames(in: source)
        let companies = companyNames(in: source).filter { company in !products.contains { $0.overlaps(company) } }
        let missingProducts = products.filter { range in
            translation.range(of: source[range].prefix { $0 != " " }, options: .caseInsensitive) == nil
        }
        let missingCompanies = companies.filter { translation.range(of: source[$0], options: .caseInsensitive) == nil }
        return (missingProducts + missingCompanies).sorted { $0.lowerBound < $1.lowerBound }
    }

    // MARK: Summaries cut short

    /// An English summary cut short in the middle of a word ("…on its o…") without the piece of the word, which
    /// the models would otherwise guess at ("在它的o上"). Summaries are cut at a fixed length, so the last
    /// word before the "…" is nearly always cut; when it wasn't, dropping it costs one word.
    public static func droppingCutWord(_ text: String) -> String {
        guard text.hasSuffix("…"), let space = text.dropLast().lastIndex(of: " ") else { return text }
        return text[..<space].trimmingCharacters(in: .whitespaces) + "…"
    }

    // MARK: Polish

    /// Fixes the habits of the translation models: Chinese tech media write "AI" where the models write
    /// 人工智能, a headline (a source without a full stop at the end) gets none in the translation either,
    /// and a summary that was cut short with "…" keeps its ellipsis.
    public static func polish(_ translation: String, source: String, target: Locale.Language) -> String {
        var text = translation.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "...", with: "…")
        if target.languageCode == .chinese {
            text = text.replacingOccurrences(of: "人工智能", with: "AI")
        }
        let source = source.trimmingCharacters(in: .whitespacesAndNewlines)
        let fullStops: Set<Character> = [".", "。"]
        if source.hasSuffix("…") || source.hasSuffix("...") {
            while let last = text.last, fullStops.contains(last) || last == "…" {
                text.removeLast()
            }
            text += "…"
        } else if let last = source.last, !".!?。！？".contains(last), let end = text.last, fullStops.contains(end) {
            text.removeLast()
        }
        return text
    }

    // MARK: Private

    /// A capitalized word (or one like "iPhone"), a version such as "4", "S26" or "1.90", and the capitalized
    /// words that follow it. Not inside another word or number, nor after a currency sign or before "%".
    private static let productNamePattern = try! NSRegularExpression(
        pattern: #"(?<![\w$€£¥.-])([a-z]*[A-Z][A-Za-z]+) ([A-Z]?\d+(?:\.\d+)*)(?![\w%-]|\.\d)((?: (?:[A-Z][a-z]+|[A-Z]{2,})(?![\w'’-]))*)"#)

    /// Capitalized words that come before a number in headlines without naming a product.
    private static let commonWordsBeforeNumbers: Set<String> = [
        "top", "over", "under", "about", "around", "nearly", "almost", "only", "just", "than", "and", "or",
        "for", "with", "from", "into", "after", "before", "since", "until", "of", "in", "on", "at", "by", "to",
        "up", "the", "an", "be", "are", "were", "get", "hit", "cut", "add", "win", "lose", "cost", "pay", "take",
        "make", "turn", "raise", "reach", "hire", "fire", "lay", "buy", "sell", "save", "spend", "earn", "need",
        "part", "chapter", "day", "week", "month", "year", "hour", "minute", "episode", "season", "level", "step",
        "round", "page", "volume", "issue", "number", "phase", "act", "section", "figure", "table", "lesson",
        "version", "rule", "tip", "way", "reason", "thing", "stage", "grade", "size", "class", "type", "no",
        "january", "february", "march", "april", "may", "june", "july", "august", "september", "october",
        "november", "december", "jan", "feb", "mar", "apr", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec",
    ]

    /// True when most of the longer words after the first are lowercase, as The Verge, TechCrunch and Ars Technica
    /// write their titles and everybody writes summaries.
    private static func isSentenceCase(_ text: String) -> Bool {
        let words: [Substring] = text.split { !$0.isLetter }
        let longWords = words.dropFirst().filter { $0.count >= 4 }
        return longWords.filter { $0.first?.isLowercase == true }.count * 2 > longWords.count
    }

    /// Right after a name: "’s", or a lowercase word that can only be a verb after a noun without an article.
    private static let verbOrPossessive = #"^(?:['’]s\b| (?:[a-z]{2,}s|has|will|just|now|can|says|may|plans|wants|launched|raised|acquired|announced|introduced|released)\b)"#

    /// Words that start ordinary sentences with a verb after them ("Nothing beats…").
    private static let namesNeverFirst: Set<String> = ["Nothing", "Things", "Match", "Go", "Block", "Scale", "Switch"]

    /// Names in tech news that the models take for ordinary words. Those that Chinese readers know by a Chinese name,
    /// such as Apple (苹果) or Oracle (甲骨文), don't belong here. Those of two words are always names.
    private static let namesThatAreWords = [
        // AI
        "Character", "Claude", "Codex", "Cognition", "Copilot", "Cursor", "Figure", "Friend", "Gemini", "Glean", "Harvey",
        "Humane", "Lovable", "Muse", "Operator", "Perplexity", "Physical Intelligence", "Rabbit", "Reflection", "Runway",
        "Safe Superintelligence", "Scale", "Sierra", "Thinking Machines", "Windsurf", "World Labs",
        // Apps and services
        "Arc", "Bear", "Block", "Bluesky", "Bumble", "Canvas", "Discord", "Ghost", "Hacker News", "Hinge", "Linear", "Loom",
        "Match", "Medium", "Notion", "Obsidian", "Plaid", "Ramp", "Signal", "Slack", "Snap", "Snowflake", "Square", "Steam",
        "Stripe", "Threads", "Toast", "Wise", "Zoom",
        // Things to buy
        "Aurora", "Boom", "Echo", "Framework", "Lucid", "Nest", "Nothing", "Pixel", "Ring", "Scout", "Slate", "Surface", "Switch",
        // Space and defense
        "Astra", "Firefly", "Relativity Space", "Rocket Lab", "Shield AI",
        // Programming
        "Bun", "Curl", "Docker", "Rust", "Swift", "Zed",
    ]

    /// Whole words only: not "Ring" in "Rings", nor in "Ring-shaped".
    private static let companyNamePattern = try! NSRegularExpression(
        pattern: #"(?<![\w-])(?:"# + namesThatAreWords.sorted { $0.count > $1.count }.joined(separator: "|") + #")(?![\w-])"#)
}
