import Foundation
import NewsKit

/// Whether this Mac can translate stories into the app's language, as shown in Settings and the welcome sheet.
enum TranslationAvailability: Equatable {
    case ready
    case needsDownload
    case unsupported
    case needsNewerSystem

    static func check() async -> TranslationAvailability {
        guard #available(macOS 26.4, *) else { return .needsNewerSystem }
        switch await StoryTranslator.readiness(from: StoryTranslation.source, to: StoryTranslation.target) {
        case .ready: return .ready
        case .needsDownload: return .needsDownload
        case .unsupported: return .unsupported
        }
    }

    var canTranslate: Bool {
        self == .ready || self == .needsDownload
    }

    var explanation: LocalizedStringResource {
        switch self {
        case .ready: "Ready. Stories are translated on this Mac."
        case .needsDownload: "The languages have to be downloaded first."
        case .unsupported: "This Mac can't translate between these languages."
        case .needsNewerSystem: "Requires macOS 26.4 or later."
        }
    }
}
