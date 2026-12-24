import AppKit
import NewsKit
import SwiftUI

/// Shown over the window the first time TechNews opens, and again from Help › How to Add the Widget: the news
/// lives in widgets, and this is how to add one. It also says whether stories will be translated on this Mac.
struct WelcomeView: View {
    /// Set once the sheet has been closed, in the app's own defaults. The Help menu clears it to show the sheet again.
    static let shownKey = "welcomeShown"

    @Environment(\.dismiss) private var dismiss
    @AppStorage(NewsSettings.Key.translatesStories, store: AppGroup.defaults) private var translatesStories = true
    /// Nil while it is being checked.
    @State private var translation: TranslationAvailability?
    @AppStorage(NewsSettings.Key.look, store: AppGroup.defaults) private var look = Look.standard

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Put TechNews on Your Desktop")
                        .font(.system(size: 20, weight: .bold))
                    Text("The news lives in widgets. Adding one takes three steps.")
                        .foregroundStyle(.secondary)
                }
            }
            VStack(spacing: 10) {
                DesktopIllustration(look: look)
                    .frame(height: 150)
                    .accessibilityHidden(true)
                Picker("Look", selection: $look) {
                    ForEach(Look.allCases) { look in
                        Text(look.title).tag(look)
                    }
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            VStack(alignment: .leading, spacing: 12) {
                WelcomeStep(number: 1, title: "Right-click the desktop",
                            detail: "Choose Edit Widgets… from the menu.")
                WelcomeStep(number: 2, title: "Find TechNews",
                            detail: "Search for TechNews in the widget gallery, then drag a size onto the desktop or into Notification Center.")
                WelcomeStep(number: 3, title: "Make it yours",
                            detail: "Right-click the widget and choose Edit “Tech Headlines” to pick its category and style.")
            }
            if let translation {
                TranslationNote(availability: translation, isOn: translatesStories)
            }
            HStack {
                SettingsLink {
                    Text("Open Settings…")
                }
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(26)
        .frame(width: 500)
        .onChange(of: look) { WidgetReloader.reloadSoon() }
        .task {
            translation = await TranslationAvailability.check()
        }
    }
}

/// A numbered step: what to do, and how.
private struct WelcomeStep: View {
    let number: Int
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number, format: .number)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.accentColor.gradient))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .fontWeight(.semibold)
                Text(detail)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Whether stories will show translated, and what to do when they can't be.
private struct TranslationNote: View {
    let availability: TranslationAvailability
    let isOn: Bool

    var body: some View {
        Label {
            Text(message)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(isReady ? Color.green : Color.secondary)
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.quaternary.opacity(0.5)))
    }

    private var isReady: Bool {
        isOn && availability == .ready
    }

    private var symbol: String {
        isReady ? "character.bubble.fill" : "info.circle"
    }

    private var message: LocalizedStringResource {
        if !isOn, availability.canTranslate {
            return "Translation is off. You can turn it on in Settings › Content."
        }
        switch availability {
        case .ready:
            return StoryTranslation.target.languageCode == .chinese
                ? "English stories will show in Chinese, translated on this Mac."
                : "Chinese stories will show in English, translated on this Mac."
        case .needsDownload:
            return "To translate stories, download the languages in Settings › Content."
        case .unsupported:
            return "This Mac can't translate stories, so they show in their original language."
        case .needsNewerSystem:
            return "Translation needs macOS 26.4 or later, so stories show in their original language."
        }
    }
}

// MARK: - Illustration

/// A desktop with TechNews widgets in three sizes, and the desktop's menu with Edit Widgets… chosen.
private struct DesktopIllustration: View {
    let look: Look

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        shape
            .fill(LinearGradient(colors: [Color(red: 0.27, green: 0.36, blue: 0.86), Color(red: 0.6, green: 0.36, blue: 0.86),
                                          Color(red: 0.95, green: 0.55, blue: 0.56)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(alignment: .top) {
                // The menu bar.
                Rectangle()
                    .fill(.white.opacity(0.24))
                    .frame(height: 9)
            }
            .overlay(alignment: .topLeading) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 10) {
                        MiniWidget(kind: .small, look: look)
                            .frame(width: 52, height: 52)
                        MiniWidget(kind: .medium, look: look)
                            .frame(width: 114, height: 52)
                    }
                    MiniWidget(kind: .large, look: look)
                        .frame(width: 114, height: 114)
                }
                .padding(.top, 22)
                .padding(.leading, 18)
            }
            .overlay(alignment: .bottomTrailing) {
                DesktopMenu()
                    .padding(.trailing, 34)
                    .padding(.bottom, 22)
            }
            .clipShape(shape)
    }
}

/// A widget drawn as shapes, in either look.
private struct MiniWidget: View {
    enum Kind {
        case small, medium, large
    }

    let kind: Kind
    let look: Look

    var body: some View {
        Group {
            switch look {
            case .color: colorWidget
            case .mosaic: mosaicWidget
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .compositingGroup()
        .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
    }

    private var hue: Double {
        switch kind {
        case .small: 0.36
        case .medium: 0.08
        case .large: 0.57
        }
    }

    private var colorWidget: some View {
        PhotoTone(hue: hue, saturation: 0.5).field
            .overlay(alignment: kind == .medium ? .trailing : .top) {
                SketchPhoto(hue: hue)
                    .modifier(PhotoFade(edges: kind == .medium ? .leading : .bottom))
                    .frame(width: kind == .medium ? 66 : nil, height: kind == .medium ? nil : kind == .small ? 34 : 62)
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 4) {
                    SketchLine(width: kind == .small ? 34 : 50, height: 4)
                    SketchLine(width: kind == .small ? 22 : 38, height: 4)
                    if kind == .large {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach([60.0, 72, 52], id: \.self) { SketchLine(width: $0, height: 2.5) }
                        }
                        .opacity(0.55)
                        .padding(.top, 6)
                    }
                }
                .foregroundStyle(.white.opacity(0.92))
                .padding(8)
            }
    }

    @ViewBuilder
    private var mosaicWidget: some View {
        switch kind {
        case .small:
            VStack(spacing: 0) {
                SketchPhoto(hue: hue)
                lines([32, 20], .white, on: .block)
            }
        case .medium:
            HStack(spacing: 0) {
                SketchPhoto(hue: hue)
                    .frame(width: 44)
                lines([48, 34, 44], .primary, on: .tile)
                    .frame(maxHeight: .infinity)
                    .background(MosaicFill(surface: .tile))
            }
        case .large:
            VStack(spacing: 1.5) {
                VStack(spacing: 0) {
                    lines([60, 44], .white, on: .block)
                    SketchPhoto(hue: hue)
                }
                HStack(spacing: 1.5) {
                    ForEach([0.97, 0.36], id: \.self) { hue in
                        VStack(spacing: 0) {
                            SketchPhoto(hue: hue)
                            lines([34], .primary, on: .tile)
                        }
                    }
                }
                .frame(height: 38)
            }
            .background(MosaicFill(surface: .gap))
        }
    }

    private func lines(_ widths: [CGFloat], _ color: Color, on surface: MosaicSurface) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(widths, id: \.self) { SketchLine(width: $0, height: 3.5) }
        }
        .foregroundStyle(color.opacity(0.8))
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MosaicFill(surface: surface))
    }
}

/// The desktop's context menu with Edit Widgets… highlighted under the pointer.
private struct DesktopMenu: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            placeholder(width: 62)
            placeholder(width: 84)
            Text("Edit Widgets…")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Color.accentColor))
        }
        .padding(4)
        .frame(width: 132)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(colorScheme == .dark ? Color(white: 0.2).opacity(0.96) : Color.white.opacity(0.96)))
        .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "cursorarrow")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.black)
                .shadow(color: .white, radius: 0.5)
                .shadow(color: .white, radius: 0.5)
                .offset(x: -18, y: 12)
        }
    }

    private func placeholder(width: CGFloat) -> some View {
        Capsule()
            .fill(.primary.opacity(0.25))
            .frame(width: width, height: 4)
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
    }
}

#Preview {
    WelcomeView()
}
