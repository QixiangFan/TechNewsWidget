import NewsKit
import SwiftUI

/// How each outlet is named, and the short monogram that stands in for its logo.
enum SourceStyle {
    static func name(for sourceID: String) -> String {
        NewsSource.named(sourceID)?.name ?? sourceID
    }

    /// One to three characters.
    static func monogram(for sourceID: String) -> String {
        switch sourceID {
        case "ithome": "IT"
        case "sspai": "少"
        case "ifanr": "爱"
        case "leiphone": "雷"
        case "qbitai": "量"
        case "verge": "V"
        case "techcrunch": "TC"
        case "ars": "ars"
        case "hn": "Y"
        case "github": "GH"
        default: String(name(for: sourceID).prefix(2))
        }
    }
}
