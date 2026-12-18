import SwiftUI

/// Settings > Appearance: light or dark, and the accent color.
struct AppearanceSettings: View {
    @Bindable private var store = ThemeStore.shared

    var body: some View {
        Section {
            AccentPreview()
                .padding(.vertical, Space.xs)
            LabeledContent("Appearance") {
                HoneySegmented("Appearance", selection: $store.mode,
                               options: AppearanceMode.allCases.map { .init($0, $0.title) })
            }
            .help("System follows your Mac's light or dark setting.")
            LabeledContent("Accent color") {
                VStack(alignment: .trailing, spacing: Space.xs) {
                    HStack(spacing: Space.sm) {
                        ForEach(Theme.all) { theme in
                            AccentSwatch(theme: theme, selected: store.themeID == theme.id) {
                                store.themeID = theme.id
                            }
                        }
                    }
                    Text(store.theme.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// A small sample Kkul window in the chosen accent: the tabs, two mined
/// words, a tag, the Add button, and a switch. It redraws as people pick a color.
private struct AccentPreview: View {
    @Environment(\.colorScheme) private var scheme
    private let shape = RoundedRectangle.rounded(Radius.lg)

    var body: some View {
        // With Honey: the espresso frame, the page a cream sheet on it.
        VStack(spacing: 0) {
            tabBar
            if !Surface.isHoney { Divider() }
            content
                .background(Surface.canvas, in: .rounded(Radius.md))
                .padding([.horizontal, .bottom], Surface.isHoney ? Space.xs + 2 : 0)
        }
        .frame(height: 152)
        .background(Surface.isHoney ? Surface.frame : Surface.canvas, in: shape)
        .background(.background, in: shape)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.separator, lineWidth: 1))
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the accent color")
    }

    private var tabBar: some View {
        HStack(spacing: Space.xs) {
            ForEach(0..<3, id: \.self) { _ in
                Circle().fill(.quaternary).frame(width: 8, height: 8)
            }
            Spacer()
            HStack(spacing: 2) {
                tab("Mine", symbol: PageTab.mine.symbol, selected: true)
                tab("Grammar", symbol: PageTab.grammar.symbol, selected: false)
            }
            .padding(2)
            .background(Surface.isHoney ? Surface.frameTrack : Surface.hover, in: Capsule())
            Spacer()
            Image(systemName: Sessions.symbol)
                .font(.callout)
                .foregroundStyle(.secondary)
                .environment(\.colorScheme, Surface.isHoney ? .dark : scheme)
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, Space.sm)
    }

    private func tab(_ title: String, symbol: String, selected: Bool) -> some View {
        Label(title, systemImage: symbol)
            .environment(\.colorScheme, Surface.isHoney && !selected ? .dark : scheme)
            .font(.caption.weight(selected ? .semibold : .medium))
            .foregroundStyle(selected ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(.secondary))
            .padding(.horizontal, Space.sm)
            .frame(minHeight: 20)
            .background(selected ? Palette.accent : .clear, in: Capsule())
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(alignment: .firstTextBaseline) {
                Spacer()
                Text("1 to add").font(.caption).foregroundStyle(Palette.accentText)
            }
            task("날씨", meaning: "weather", done: true)
            task("그리움", meaning: "longing", done: false, tag: "New")
            Spacer(minLength: 0)
            // Drawn, not real controls: the preview is a picture, and real
            // controls turn gray when the window is not in front.
            HStack {
                Label("Add to Anki", systemImage: "plus")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Palette.onAccent)
                    .padding(.horizontal, Space.md)
                    .frame(height: 24)
                    .background(Palette.accent, in: Capsule())
                Spacer()
                Text("Sound").font(.caption).foregroundStyle(.secondary)
                Capsule()
                    .fill(Palette.accent)
                    .frame(width: 28, height: 16)
                    .overlay(alignment: .trailing) {
                        Circle().fill(.white).padding(2).shadow(color: .black.opacity(0.2), radius: 1, y: 1)
                    }
            }
        }
        .padding(Space.md)
    }

    private func task(_ title: String, meaning: String, done: Bool, tag: String? = nil) -> some View {
        HStack(spacing: Space.sm) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(done ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
            Text(title).font(.body.weight(.medium))
            Text(meaning).foregroundStyle(.secondary)
            Spacer()
            if let tag {
                Text(tag)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Palette.accentText)
                    .padding(.horizontal, Space.sm)
                    .padding(.vertical, 2)
                    .background(Surface.hero, in: Capsule())
            }
        }
        .font(.callout)
    }
}

/// One color dot, like the accent row in System Settings.
private struct AccentSwatch: View {
    let theme: Theme
    let selected: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            Circle()
                .fill(fill)
                .frame(width: 16, height: 16)
                .overlay {
                    if selected {
                        Circle().fill(theme.onAccent).frame(width: 6, height: 6) // grid: ok
                    }
                }
                .overlay(Circle().strokeBorder(.primary.opacity(0.15), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(theme.name)
        .accessibilityLabel(theme.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var fill: AnyShapeStyle {
        if let tint = theme.tint {
            AnyShapeStyle(tint)
        } else {
            AnyShapeStyle(AngularGradient(colors: [.red, .orange, .yellow, .green, .blue, .purple, .pink, .red],
                                          center: .center))
        }
    }
}
