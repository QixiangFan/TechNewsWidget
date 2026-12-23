import SwiftUI

/// How the widgets and the window show a story that was opened already (see `ReadStore`): a gray title and a
/// lighter summary next to a faded picture, or, where the title sits on a photo, dimmer white text over a darker
/// photo with little color.
nonisolated enum ReadStyle {
    /// Pictures beside a title, and the outlet's color in a title, fade to this.
    static let fadedOpacity = 0.45
    /// A photo under white text loses most of its color and darkens instead, so the text stays legible.
    static let photoSaturation = 0.25
    /// Black laid over that photo.
    static let photoDimming = 0.3
    static let photoTextOpacity = 0.7

    static func title(_ isRead: Bool) -> HierarchicalShapeStyle { isRead ? .secondary : .primary }
    static func summary(_ isRead: Bool) -> HierarchicalShapeStyle { isRead ? .tertiary : .secondary }
}

extension View {
    /// Tells VoiceOver that a story was opened already.
    func readAccessibilityValue(_ isRead: Bool) -> some View {
        accessibilityValue(isRead ? Text("Read", comment: "VoiceOver: a story that was opened already") : Text(verbatim: ""))
    }
}
