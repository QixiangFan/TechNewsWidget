#if canImport(Translation)
import Foundation
import os
import Translation

/// Translates headlines and summaries on this Mac with Apple's Translation framework; nothing leaves the Mac.
///
/// It asks for the Apple Intelligence models ("high fidelity"), which are on the Mac whenever Apple
/// Intelligence is on, and otherwise uses the translation models the person has downloaded. One session
/// translates text after text: the system translates one text at a time anyway (about 0.4 seconds each).
/// `TranslationText` decides what to translate and fixes the models' habits.
@available(macOS 26.4, *)
public actor StoryTranslator {
    public enum Readiness: Sendable {
        /// Translations work right away.
        case ready
        /// The languages have to be downloaded first, which only the app can ask for.
        case needsDownload
        /// This Mac can't translate between the languages.
        case unsupported
    }

    /// The language translated from; texts in other languages are left alone.
    public nonisolated let source: Locale.Language
    /// The language translated into.
    public nonisolated let target: Locale.Language

    private let session: TranslationSession
    /// Set once the languages turn out to be missing, so the rest of a batch is skipped.
    private var isUnavailable = false

    private static let logger = Logger(subsystem: "com.qixiangfan.TechNews", category: "Translation")

    public init(from source: Locale.Language, to target: Locale.Language) {
        self.source = source
        self.target = target
        session = TranslationSession(installedSource: source, target: target, preferredStrategy: .highFidelity)
    }

    /// Whether this Mac can translate from `source` into `target` without asking the person for anything.
    public static func readiness(from source: Locale.Language, to target: Locale.Language) async -> Readiness {
        switch await LanguageAvailability(preferredStrategy: .highFidelity).status(from: source, to: target) {
        case .installed: .ready
        case .supported: .needsDownload
        default: .unsupported
        }
    }

    /// Translates the texts written in `source`, in order, until `deadline`, and returns the translations
    /// keyed by original text. A text that fails is skipped; when the languages aren't installed, nothing is
    /// translated.
    public func translate(_ texts: [String], until deadline: ContinuousClock.Instant? = nil) async -> [String: String] {
        var translations: [String: String] = [:]
        for text in texts where translations[text] == nil && TranslationText.needsTranslation(text, from: source) {
            if isUnavailable || Task.isCancelled { break }
            if let deadline, ContinuousClock.now >= deadline { break }
            do {
                translations[text] = try await translate(text)
            } catch {
                if [TranslationError.notInstalled, .unsupportedLanguagePairing, .unsupportedSourceLanguage,
                    .unsupportedTargetLanguage].contains(where: { $0 ~= error }) {
                    isUnavailable = true
                }
                let outcome = isUnavailable ? "stopping" : "skipping the text"
                Self.logger.error("Translating failed, \(outcome, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        return translations
    }

    /// One text with `TranslationText`'s fixes: a Hacker News label stays as it is, a word cut off at the end
    /// of a summary is left out, and a product or company name the model translated word by word is kept by translating
    /// once more with the name marked to stay.
    private func translate(_ text: String) async throws -> String? {
        let split = TranslationText.splitPostType(text)
        var body = split?.rest ?? text
        if source.languageCode == .english {
            body = TranslationText.droppingCutWord(body)
        }
        var translation = try await session.translate(body).targetText
        let missingNames = TranslationText.names(in: body, missingFrom: translation)
        if !missingNames.isEmpty {
            var marked = AttributedString(body)
            for range in missingNames {
                guard let lower = AttributedString.Index(range.lowerBound, within: marked),
                      let upper = AttributedString.Index(range.upperBound, within: marked) else { continue }
                marked[lower..<upper].skipsTranslation = true
            }
            translation = try await session.translate(marked).targetText
        }
        translation = TranslationText.polish(translation, source: body, target: target)
        guard !translation.isEmpty else { return nil }
        return split.map { TranslationText.joinPostType($0.label, translation, target: target) } ?? translation
    }
}
#endif
