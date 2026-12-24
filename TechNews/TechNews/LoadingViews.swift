import SwiftUI

// Stand-ins for the stories, with a sheen sweeping across while headlines load.

/// The lead story's lines of text on the color field.
struct HeroTextSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            line(width: 130, height: 11)
            line(width: 420, height: 30)
            line(width: 300, height: 30)
            line(width: 380, height: 12)
        }
        .shimmering()
        .accessibilityHidden(true)
    }

    private func line(width: CGFloat, height: CGFloat) -> some View {
        Capsule().fill(.white.opacity(0.12)).frame(width: width, height: height)
    }
}

struct CardSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .aspectRatio(1.72, contentMode: .fit)
            Capsule().frame(height: 12)
            Capsule().frame(width: 90, height: 9)
        }
        .foregroundStyle(.primary.opacity(0.08))
    }
}

struct MosaicSkeleton: View {
    let columnCount: Int
    let leadHeight: CGFloat

    var body: some View {
        VStack(spacing: MosaicWindow.gap) {
            MosaicFill(surface: .block)
                .frame(height: leadHeight)
            HStack(spacing: MosaicWindow.gap) {
                ForEach(0..<columnCount, id: \.self) { _ in MosaicFill(surface: .tile) }
            }
            .frame(height: 280)
        }
        .shimmering()
        .accessibilityLabel(Text("Loading"))
    }
}

extension View {
    /// A soft band of light sweeping across the view, left to right, over and over.
    func shimmering() -> some View {
        modifier(Shimmer())
    }
}

private struct Shimmer: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .overlay {
                if !reduceMotion {
                    GeometryReader { proxy in
                        LinearGradient(colors: [.clear, .white.opacity(0.18), .clear], startPoint: .leading,
                                       endPoint: .trailing)
                            .frame(width: proxy.size.width * 0.45)
                            .offset(x: (phase * 1.45 - 0.45) * proxy.size.width)
                    }
                    .mask(content)
                    .allowsHitTesting(false)
                }
            }
            .onAppear {
                withAnimation(.linear(duration: 1.5).repeatForever(autoreverses: false)) {
                    phase = 1
                }
            }
    }
}
