import SwiftUI

/// How the widgets and the window show a story that was opened already (see `ReadStore`): a paler title and summary
/// next to a faded picture. A photo that fills the background loses most of its color and darkens instead.
nonisolated enum ReadStyle {
    static let fadedOpacity = 0.45
    static let photoSaturation = 0.25
    /// Black laid over that photo.
    static let photoDimming = 0.3

    static func title(_ isRead: Bool) -> HierarchicalShapeStyle { isRead ? .secondary : .primary }
    static func summary(_ isRead: Bool) -> HierarchicalShapeStyle { isRead ? .tertiary : .secondary }
}

extension View {
    /// Tells VoiceOver that a story was opened already.
    func readAccessibilityValue(_ isRead: Bool) -> some View {
        accessibilityValue(isRead ? Text("Read", comment: "VoiceOver: a story that was opened already") : Text(verbatim: ""))
    }

    /// A background photo, once its story was opened.
    func readPhoto(_ isRead: Bool) -> some View {
        saturation(isRead ? ReadStyle.photoSaturation : 1)
            .overlay(.black.opacity(isRead ? ReadStyle.photoDimming : 0))
    }
}
