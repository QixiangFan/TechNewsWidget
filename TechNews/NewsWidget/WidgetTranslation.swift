import Foundation
import NewsKit
import os

/// Translates what the widgets show, within the few seconds a refresh may take (see `StoryTranslation`).
enum WidgetTranslation {
    private static let logger = Logger(subsystem: "com.qixiangfan.TechNews", category: "Widget")

    /// Translates the texts of `items` that aren't in `stored`, in order, until `budget` runs out. Returns the new
    /// translations and whether time ran out. Does nothing while Settings turn translating off.
    static func translate(_ items: [NewsItem], settings: NewsSettings, stored: [String: String],
                          budget: Duration) async -> (translations: [String: String], ranOutOfTime: Bool) {
        guard settings.translatesStories, #available(macOS 26.4, *) else { return ([:], false) }
        var seen = Set<String>()
        let missing = items.map(\.untranslated).flatMap(\.translatableTexts).filter { text in
            stored[text] == nil && seen.insert(text).inserted
                && TranslationText.needsTranslation(text, from: StoryTranslation.source)
        }
        guard !missing.isEmpty else { return ([:], false) }
        let clock = ContinuousClock()
        let start = clock.now
        let translations = await StoryTranslator.intoAppLanguage().translate(missing, until: start + budget)
        let seconds = (clock.now - start).formatted(.units(allowed: [.seconds], fractionalPart: .show(length: 1)))
        logger.notice("Translated \(translations.count) of \(missing.count) texts in \(seconds, privacy: .public)")
        return (translations, clock.now - start >= budget)
    }
}
