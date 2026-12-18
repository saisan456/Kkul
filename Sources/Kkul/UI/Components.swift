import SwiftUI

/// Kkul's buttons. The system's bordered style draws a see-through honey
/// fill with honey text, which disappears on the cream canvas. These stay
/// solid and readable, in front and background windows alike.
///   .buttonStyle(.honey)            secondary: a raised card-colored pill
///   .buttonStyle(.honeyProminent)   the one primary action on a page
/// Pages get `.honey` as their default (ContentView, SettingsView), so a plain
/// `Button` is already styled. Explicit styles (.plain, .borderless, .link) win.
struct HoneyButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        HoneyButtonBody(configuration: configuration, prominent: prominent)
    }
}

extension ButtonStyle where Self == HoneyButtonStyle {
    static var honey: HoneyButtonStyle { HoneyButtonStyle() }
    static var honeyProminent: HoneyButtonStyle { HoneyButtonStyle(prominent: true) }
}

private struct HoneyButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let prominent: Bool
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        configuration.label
            .font(.body.weight(prominent ? .semibold : .medium))
            .foregroundStyle(foreground)
            .padding(.horizontal, Space.md)
            .frame(minHeight: Layout.buttonHeight)
            .background(fill, in: Capsule())
            .overlay {
                if !prominent {
                    Capsule().strokeBorder(Surface.hairline, lineWidth: 1)
                }
            }
            .overlay {
                // Hover lifts, a press darkens.
                Capsule().fill(configuration.isPressed ? Color.black.opacity(0.08)
                               : hovering && isEnabled ? Color.white.opacity(prominent ? 0.14 : 0.25) : .clear)
            }
            // Raised like every card-colored control; the primary one glows honey instead.
            .modifier(ButtonLift(prominent: prominent, isEnabled: isEnabled))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.quick, value: configuration.isPressed)
            .animation(Motion.hover, value: hovering)
            .contentShape(Capsule())
            .onHover { hovering = $0 }
    }

    private var fill: Color {
        if prominent { return isEnabled ? Palette.accent : Surface.hover }
        return Surface.card
    }

    private var foreground: AnyShapeStyle {
        if prominent { return isEnabled ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(.secondary) }
        return isEnabled ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary)
    }

}

private struct ButtonLift: ViewModifier {
    let prominent: Bool
    let isEnabled: Bool

    func body(content: Content) -> some View {
        if !isEnabled {
            content
        } else if prominent {
            content.shadow(color: Palette.accent.opacity(0.35), radius: 4, y: 1)
        } else {
            content.elevation(.raised)
        }
    }
}
