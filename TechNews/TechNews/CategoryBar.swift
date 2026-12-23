import NewsKit
import SwiftUI

/// The tabs: the built-in categories, then the user's topics and a button that adds one. The selected tab's
/// colored capsule slides to the new tab; ⌘1–⌘9 switch tabs. Tabs that don't fit the window scroll.
struct CategoryBar: View {
    let sections: [NewsSection]
    /// `NewsSection.id` of the selected tab.
    @Binding var selection: String
    @Namespace private var namespace
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        ViewThatFits(in: .horizontal) {
            tabs
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    tabs
                }
                // Room for the selected tab's shadow, and tabs that run to the window's edge.
                .scrollClipDisabled()
                .onAppear { proxy.scrollTo(selection) }
                .onChange(of: selection) {
                    withAnimation(.smooth) { proxy.scrollTo(selection) }
                }
            }
        }
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                CategoryTab(section: section, isSelected: selection == section.id, namespace: namespace) {
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                        selection = section.id
                    }
                }
                .keyboardShortcut(index < 9 ? KeyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command) : nil)
                .id(section.id)
            }
            Button {
                SettingsTab.open(.topics, with: openSettings)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.secondary)
                    .padding(8)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Add or edit topics")
            .accessibilityLabel(Text("Add or edit topics"))
        }
    }
}

private struct CategoryTab: View {
    let section: NewsSection
    let isSelected: Bool
    let namespace: Namespace.ID
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: section.symbolName)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(section.accentColor))
                section.title
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                    .lineLimit(1)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .background {
                if isSelected {
                    Capsule()
                        .fill(section.accentColor.gradient)
                        .shadow(color: section.accentColor.opacity(0.35), radius: 8, y: 3)
                        .matchedGeometryEffect(id: "selection", in: namespace)
                } else if isHovered {
                    Capsule().fill(.quaternary)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
