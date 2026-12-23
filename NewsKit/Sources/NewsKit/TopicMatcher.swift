import Foundation

/// Finds the stories about a subject by the words in their titles. No AI is involved.
struct TopicMatcher: Sendable {
    /// Nil when there are no words, which matches nothing.
    private let expression: NSRegularExpression?

    /// `words` match like muted words (see `NewsItem.mentions(anyOf:)`): whole words in English, anywhere in Chinese.
    init(words: [String]) {
        let patterns = words.compactMap(NewsItem.pattern(for:))
        expression = patterns.isEmpty ? nil : try? NSRegularExpression(pattern: patterns.joined(separator: "|"))
    }

    /// Sources whose summary counts as well as the title: a GitHub title is only the repository's name, and
    /// 量子位 often doesn't name the subject in the title. Elsewhere a summary may mention it in passing.
    private static let sourceIDsMatchedBySummary: Set<String> = ["github", "qbitai"]

    func covers(_ item: NewsItem) -> Bool {
        guard let expression else { return false }
        let summary = Self.sourceIDsMatchedBySummary.contains(item.sourceID) ? item.summary : nil
        let text = [item.title, summary].compactMap { $0 }.joined(separator: "\n").foldedForMatching
        return expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
}
