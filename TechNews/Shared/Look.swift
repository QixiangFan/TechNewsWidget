import NewsKit
import SwiftUI

// The two looks of the window and the widgets, which the user picks in Settings, and the colors they are made of.

nonisolated enum Look: String, CaseIterable, Identifiable {
    /// A photo fades into a deep field of its own color, and the text sits on that field.
    case color
    /// Pictures run to every edge, separated by hairline gaps, with the text on panels next to them.
    case mosaic

    static let standard = Look.color

    var id: String { rawValue }
}

extension PhotoTone {
    /// Behind white text: dark enough for it whatever the hue.
    var field: Color { Color(hue: hue, saturation: min(0.62, saturation * 1.15), brightness: 0.24) }
    /// Laid over the top of the photo, behind the header: just enough for white text, so a dark photo stays as it is.
    var headerShade: LinearGradient {
        let color = Color(hue: hue, saturation: min(0.66, saturation * 1.2), brightness: 0.13)
        let strength = 0.35 + 0.5 * brightness
        return LinearGradient(stops: [
            .init(color: color.opacity(strength), location: 0),
            .init(color: color.opacity(strength * 0.85), location: 0.5),
            .init(color: color.opacity(0), location: 1),
        ], startPoint: .top, endPoint: .bottom)
    }

    /// The page under the window's lead story: paper, or near-black, with a hint of the hue.
    func page(_ colorScheme: ColorScheme) -> Color {
        colorScheme == .dark
            ? Color(hue: hue, saturation: min(0.22, saturation * 0.35), brightness: 0.115)
            : Color(hue: hue, saturation: min(0.04, saturation * 0.08), brightness: 0.975)
    }

    /// The Daily Digest without a photo: the sky before sunrise.
    static let morning = PhotoTone(hue: 0.63, saturation: 0.55)
    /// For the stories saved to read later.
    static let bookshelf = PhotoTone(hue: 0.09, saturation: 0.45)
}

extension NewsSection {
    /// The field of a story without a photo.
    var tone: PhotoTone {
        switch self {
        case .category(.hackerNews): PhotoTone(hue: 0.055, saturation: 0.5)
        case .category(.github): PhotoTone(hue: 0.68, saturation: 0.35)
        case .category: .neutral
        case let .topic(topic): PhotoTone(hue: NewsTopic.hues[abs(topic.color) % NewsTopic.hues.count], saturation: 0.38)
        }
    }
}

/// The surfaces of the Mosaic look.
enum MosaicSurface {
    /// Under the lead story, with white text.
    case block
    /// Under every other story, with the usual text colors.
    case tile
    /// The line between two tiles.
    case gap

    func color(_ colorScheme: ColorScheme) -> Color {
        switch (self, colorScheme) {
        case (.block, .dark): Color(red: 0.075, green: 0.08, blue: 0.09)
        case (.block, _): Color(red: 0.13, green: 0.14, blue: 0.155)
        case (.tile, .dark): Color(red: 0.155, green: 0.16, blue: 0.175)
        case (.tile, _): Color(red: 0.945, green: 0.95, blue: 0.955)
        case (.gap, .dark): Color(red: 0.03, green: 0.03, blue: 0.035)
        case (.gap, _): .white
        }
    }
}

struct MosaicFill: View {
    let surface: MosaicSurface
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Rectangle().fill(surface.color(colorScheme))
    }
}

extension View {
    /// White text in three strengths, for a color field or a `MosaicSurface.block`.
    func onDarkSurface(_ isOn: Bool = true) -> some View {
        modifier(DarkSurfaceText(isOn: isOn))
    }
}

private struct DarkSurfaceText: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn {
            content.foregroundStyle(.white, .white.opacity(0.7), .white.opacity(0.52))
        } else {
            content
        }
    }
}

/// Lets a photo melt into the field behind it, away from the sides the text is on.
struct PhotoFade: ViewModifier {
    var edges: Edge.Set

    func body(content: Content) -> some View {
        content
            .mask(gradient(edges.contains(.bottom), from: .bottom, to: .top))
            .mask(gradient(edges.contains(.leading), from: .leading, to: .trailing))
            .mask(gradient(edges.contains(.trailing), from: .trailing, to: .leading))
    }

    @ViewBuilder
    private func gradient(_ isOn: Bool, from start: UnitPoint, to end: UnitPoint) -> some View {
        if isOn {
            LinearGradient(stops: [
                .init(color: .clear, location: 0),
                .init(color: .black.opacity(0.18), location: 0.2),
                .init(color: .black.opacity(0.7), location: 0.4),
                .init(color: .black, location: 0.6),
            ], startPoint: start, endPoint: end)
        } else {
            Rectangle()
        }
    }
}
