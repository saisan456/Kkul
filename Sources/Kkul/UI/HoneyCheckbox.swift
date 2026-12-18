import SwiftUI

/// Kkul's checkbox: a honey box that dips and springs back when you tick it,
/// with the check drawn like a pen stroke inside it (owner's pick: 4.1 A + B,
/// 2026-11-21). Still a Toggle, so Space, clicks, and VoiceOver work as before.
///
///     Toggle("Add", isOn: $isOn).toggleStyle(.honeyCheckbox)
struct HoneyCheckboxStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HoneyCheckboxBody(configuration: configuration)
    }
}

extension ToggleStyle where Self == HoneyCheckboxStyle {
    static var honeyCheckbox: HoneyCheckboxStyle { HoneyCheckboxStyle() }
}

private struct HoneyCheckboxBody: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.onHoneySelection) private var onHoney
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let isOn = configuration.isOn
        Button { configuration.isOn.toggle() } label: {
            ZStack {
                RoundedRectangle.rounded(Self.corner)
                    .fill(isOn ? boxFill : AnyShapeStyle(Surface.card))
                RoundedRectangle.rounded(Self.corner)
                    .strokeBorder(isOn ? AnyShapeStyle(.clear) : borderColor, lineWidth: 1.5) // grid: ok checkbox stroke weight, matched to the system checkbox
                CheckStroke()
                    .trim(from: 0, to: isOn ? 1 : 0)
                    .stroke(checkColor, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)) // grid: ok checkbox stroke weight, matched to the system checkbox
                    .padding(Self.size * 0.2)
                    .animation(isOn ? Motion.draw.delay(0.04) : Motion.quick, value: isOn)
            }
            .frame(width: Self.size, height: Self.size)
            .animation(Motion.quick, value: isOn)
            // The squish: dip, overshoot, settle. Plays on tick and untick, never on first layout.
            .keyframeAnimator(initialValue: 1.0, trigger: Motion.reduceMotion ? false : isOn) { box, scale in
                box.scaleEffect(scale)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(0.78, duration: Motion.Beat.squish * 0.35)
                    SpringKeyframe(1.15, duration: Motion.Beat.squish * 0.35)
                    CubicKeyframe(1, duration: Motion.Beat.squish * 0.3)
                }
            }
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }

    private static let size: CGFloat = 16
    private static let corner: CGFloat = 4

    /// On a selected row the row is already honey, so the box turns ink.
    private var boxFill: AnyShapeStyle { onHoney ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(Palette.accent) }
    private var checkColor: Color { onHoney ? Palette.accent : Palette.onAccent }
    private var borderColor: AnyShapeStyle { onHoney ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(Surface.checkboxBorder) }
}

/// The check mark, drawn left to right so `trim` reads as a pen stroke.
private struct CheckStroke: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.55))
            p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.38, y: rect.maxY - rect.height * 0.08))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.08))
        }
    }
}
