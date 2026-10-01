import Foundation
import NewsKit

/// Stories in the other language of the sources are shown translated into the language TechNews speaks:
/// English ones into Chinese when the app runs in Chinese, Chinese ones into English otherwise. The widget
/// translates what it shows while it refreshes and the window translates what it shows; both keep the
/// translations in `TranslationStore.shared`, so each text is translated once. Turned on and off with
/// `NewsSettings.Key.translatesStories`.
nonisolated enum StoryTranslation {
    /// The app's own language, as picked from its localizations (English, Simplified Chinese).
    static let target = Locale.Language(identifier: Bundle.main.preferredLocalizations.first ?? "en")
    /// The language translated from.
    static let source = Locale.Language(identifier: target.languageCode == .chinese ? "en" : "zh-Hans")

    /// The stored translations of the texts of `items`, keyed by original text.
    static func storedTranslations(of items: [NewsItem]) -> [String: String] {
        TranslationStore.shared.translations(for: items.flatMap(\.translatableTexts))
    }
}

extension TranslationStore {
    /// Translations into the app's language, next to the widget's headlines in the App Group.
    nonisolated static let shared = TranslationStore(directory: AppGroup.cacheDirectory, language: StoryTranslation.target)
}

@available(macOS 26.4, *)
extension StoryTranslator {
    /// A translator from the other language of the sources into the app's language.
    nonisolated static func intoAppLanguage() -> StoryTranslator {
        StoryTranslator(from: StoryTranslation.source, to: StoryTranslation.target)
    }
}
