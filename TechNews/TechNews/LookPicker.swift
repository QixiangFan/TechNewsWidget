import NewsKit
import SwiftUI

extension Look {
    var title: LocalizedStringResource {
        switch self {
        case .color: "Color"
        case .mosaic: "Mosaic"
        }
    }

    var explanation: LocalizedStringResource {
        switch self {
        case .color: "Takes its color from the lead story's photo."
        case .mosaic: "Pictures from edge to edge, with a sidebar."
        }
    }
}

/// The two looks side by side, drawn small. The window and the widgets change as soon as one is clicked.
struct LookPicker: View {
    @AppStorage(NewsSettings.Key.look, store: AppGroup.defaults) private var look = Look.standard

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            ForEach(Look.allCases) { option in
                let isSelected = look == option
                Button {
                    withAnimation(.easeOut(duration: 0.25)) { look = option }
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        LookThumbnail(look: option)
                            .aspectRatio(1.6, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.primary.opacity(0.12), lineWidth: 0.5))
                            .padding(3)
                            .overlay {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2.5)
                            }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.title)
                                .fontWeight(isSelected ? .semibold : .regular)
                            Text(option.explanation)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 3)
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .onChange(of: look) { WidgetReloader.reloadSoon() }
    }
}

/// The window in shapes.
private struct LookThumbnail: View {
    let look: Look
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width, height = proxy.size.height
            switch look {
            case .color:
                let tone = PhotoTone(hue: 0.57, saturation: 0.5)
                VStack(alignment: .leading, spacing: 0) {
                    tone.field
                        .overlay(alignment: .trailing) {
                            SketchPhoto(hue: 0.57)
                                .modifier(PhotoFade(edges: .leading))
                                .frame(width: width * 0.7)
                        }
                        .overlay(alignment: .bottomLeading) {
                            VStack(alignment: .leading, spacing: 4) {
                                SketchLine(width: width * 0.36, height: 5).foregroundStyle(.white)
                                SketchLine(width: width * 0.24, height: 5).foregroundStyle(.white)
                                SketchLine(width: width * 0.3, height: 2.5).foregroundStyle(.white.opacity(0.5))
                            }
                            .padding(width * 0.06)
                        }
                        .frame(height: height * 0.58)
                    HStack(spacing: width * 0.04) {
                        ForEach([0.36, 0.08, 0.97], id: \.self) { hue in
                            VStack(alignment: .leading, spacing: 3) {
                                SketchPhoto(hue: hue)
                                    .clipShape(RoundedRectangle(cornerRadius: 2.5))
                                SketchLine(width: width * 0.2, height: 2.5)
                                    .foregroundStyle(.primary.opacity(0.4))
                            }
                        }
                    }
                    .padding(width * 0.06)
                }
                .background(tone.page(colorScheme))
            case .mosaic:
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(0..<5, id: \.self) { index in
                            SketchLine(width: width * 0.12, height: 3)
                                .foregroundStyle(.primary.opacity(index == 1 ? 0.8 : 0.25))
                        }
                    }
                    .padding(.horizontal, width * 0.035)
                    .padding(.top, height * 0.16)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .background(MosaicFill(surface: .tile))
                    HStack(spacing: 1.5) {
                        VStack(alignment: .leading, spacing: 0) {
                            SketchPhoto(hue: 0.57)
                            VStack(alignment: .leading, spacing: 4) {
                                SketchLine(width: width * 0.32, height: 5).foregroundStyle(.white)
                                SketchLine(width: width * 0.16, height: 2.5).foregroundStyle(.white.opacity(0.5))
                            }
                            .padding(width * 0.035)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(MosaicFill(surface: .block))
                        }
                        VStack(spacing: 1.5) {
                            ForEach([0.36, 0.08], id: \.self) { hue in
                                VStack(alignment: .leading, spacing: 0) {
                                    SketchPhoto(hue: hue)
                                    SketchLine(width: width * 0.17, height: 2.5)
                                        .foregroundStyle(.primary.opacity(0.5))
                                        .padding(width * 0.025)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(MosaicFill(surface: .tile))
                                }
                            }
                        }
                        .frame(width: width * 0.27)
                    }
                    .background(MosaicFill(surface: .gap))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A landscape in two colors, standing in for a photo.
struct SketchPhoto: View {
    let hue: Double

    var body: some View {
        LinearGradient(stops: [
            .init(color: Color(hue: hue, saturation: 0.45, brightness: 0.78), location: 0),
            .init(color: Color(hue: hue, saturation: 0.2, brightness: 0.92), location: 0.62),
            .init(color: Color(hue: hue, saturation: 0.55, brightness: 0.42), location: 0.63),
            .init(color: Color(hue: hue, saturation: 0.6, brightness: 0.32), location: 1),
        ], startPoint: .top, endPoint: .bottom)
    }
}

/// A line of text.
struct SketchLine: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        Capsule().frame(width: width, height: height)
    }
}
