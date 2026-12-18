import SwiftUI

/// The drop's speech bubble: a cream card with a hairline and a tail toward the drop. The words
/// type themselves out; Return (or a click) finishes them at once.
struct SpeechBubble: View {
    @Environment(AppModel.self) private var model
    let text: String
    var tail: Edge = .leading
    @State private var shown = 0

    var body: some View {
        let plain = Self.plain(text)
        let done = shown >= plain.count
        ZStack(alignment: .topLeading) {
            // The full text, hidden, holds the size so the bubble doesn't grow as it types.
            Text(Self.markdown(text)).hidden()
            if done {
                Text(Self.markdown(text))
            } else {
                Text(verbatim: String(plain.prefix(shown)))
            }
        }
        .font(.body)
        .foregroundStyle(.primary)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Space.lg)
        .padding(.vertical, Space.md)
        .frame(maxWidth: Layout.tourBubble, alignment: .leading)
        .background(BubbleShape(tail: tail).fill(Surface.card))
        .overlay(BubbleShape(tail: tail).stroke(Surface.hairline, lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { shown = plain.count }
        .task(id: text) {
            let plain = Self.plain(text)
            guard !Motion.reduceMotion, !Snapshot.isRunning else { shown = plain.count; return }
            shown = 0
            model.tour.isTyping = true
            while shown < plain.count {
                try? await Task.sleep(for: Motion.typeTick)
                if Task.isCancelled { return }
                shown = min(plain.count, shown + 2)
            }
            model.tour.isTyping = false
        }
        .onChange(of: model.tour.finishTyping) {
            shown = plain.count
            model.tour.isTyping = false
        }
        .accessibilityElement()
        .accessibilityLabel(plain)
    }

    private static func plain(_ text: String) -> String { text.replacingOccurrences(of: "**", with: "") }
    private static func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text)) ?? AttributedString(text)
    }
}

/// A rounded card with a small tail on one side (leading: toward a drop on the left;
/// bottom: toward a drop below).
struct BubbleShape: Shape {
    var tail: Edge
    /// Passed in, since a shape draws off the main actor: Radius.md, Space.sm, Space.xl.
    var radius: CGFloat
    var size: CGFloat
    var tailOffset: CGFloat

    @MainActor init(tail: Edge, radius: CGFloat = Radius.md, size: CGFloat = Space.sm, tailOffset: CGFloat = Space.xl) {
        self.tail = tail
        self.radius = radius
        self.size = size
        self.tailOffset = tailOffset
    }

    func path(in rect: CGRect) -> Path {
        var path = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
        var tip = Path()
        switch tail {
        case .top:
            tip.move(to: CGPoint(x: rect.midX - size, y: rect.minY + 0.5))
            tip.addLine(to: CGPoint(x: rect.midX, y: rect.minY - size))
            tip.addLine(to: CGPoint(x: rect.midX + size, y: rect.minY + 0.5))
        case .bottom:
            tip.move(to: CGPoint(x: rect.midX - size, y: rect.maxY - 0.5))
            tip.addLine(to: CGPoint(x: rect.midX, y: rect.maxY + size))
            tip.addLine(to: CGPoint(x: rect.midX + size, y: rect.maxY - 0.5))
        default:
            let y = min(rect.minY + tailOffset, rect.midY)
            tip.move(to: CGPoint(x: rect.minX + 0.5, y: y - size))
            tip.addLine(to: CGPoint(x: rect.minX - size, y: y))
            tip.addLine(to: CGPoint(x: rect.minX + 0.5, y: y + size))
        }
        path.addPath(tip)
        return path.normalized()
    }
}

/// How far through the tour you are: a honey bar that fills, a little drop riding its edge.
struct HoneyProgress: View {
    let fraction: Double

    var body: some View {
        GeometryReader { proxy in
            let width = max(Space.md, proxy.size.width * fraction)
            ZStack(alignment: .leading) {
                Capsule().fill(Surface.hover)
                Capsule().fill(Palette.accent)
                    .frame(width: width)
                    .overlay(alignment: .trailing) {
                        // A soft highlight along the honey.
                        Capsule().fill(Surface.heat(1).opacity(0.7))
                            .frame(width: min(width * 0.3, Space.section * 2), height: Space.xs - 1)
                            .padding(.trailing, Space.sm)
                            .offset(y: -Space.xs / 2) // grid: ok highlight, not layout
                    }
                DropletShape()
                    .fill(Palette.accent)
                    .frame(width: Space.sm + 1, height: Space.md - 1)
                    .offset(x: width - Space.sm, y: Space.md) // grid: ok the drop riding the bar's edge
            }
        }
        .frame(height: Space.md)
        .animation(Motion.appear, value: fraction)
        .accessibilityElement()
        .accessibilityLabel("Tour progress")
        .accessibilityValue(fraction.formatted(.percent.precision(.fractionLength(0))))
    }
}

/// The tour's chunky buttons: honey with a darker edge underneath that they press into.
/// `prominent: false` is the quiet partner (Back, Skip, Later).
struct PressableButtonStyle: ButtonStyle {
    var prominent = true

    func makeBody(configuration: Configuration) -> some View {
        PressableBody(configuration: configuration, prominent: prominent)
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
    static var pressableQuiet: PressableButtonStyle { PressableButtonStyle(prominent: false) }
}

private struct PressableBody: View {
    let configuration: ButtonStyleConfiguration
    let prominent: Bool
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let pressed = configuration.isPressed
        configuration.label
            .font(.body.weight(prominent ? .semibold : .medium))
            .foregroundStyle(prominent ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(.primary))
            .padding(.horizontal, Space.xxl)
            .padding(.vertical, Space.sm + Space.xs / 2)
            .background {
                let shape = RoundedRectangle.rounded(Radius.md)
                ZStack {
                    shape.fill(prominent ? Palette.accentEdge : Surface.hairline)
                        .offset(y: pressed ? 0 : Space.xs) // grid: ok the edge it presses into
                    shape.fill(prominent ? (hovering ? Surface.heat(2) : Palette.accent) : (hovering ? Surface.hover : Surface.card))
                    if !prominent { shape.strokeBorder(Surface.hairline, lineWidth: 2) }
                }
            }
            .offset(y: pressed ? Space.xs : 0) // grid: ok pressing down
            .padding(.bottom, Space.xs)
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .animation(Motion.hover, value: hovering)
            .animation(Motion.press, value: pressed)
    }
}

/// A big answer card (Japanese, grammar courses): a ring and honey tint when picked,
/// the same pressable edge as the buttons.
struct ChoiceCardStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle.rounded(Radius.md + Space.xs / 2)
        let pressed = configuration.isPressed
        configuration.label
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(Space.lg)
            .background {
                ZStack {
                    shape.fill(isSelected ? Palette.accentEdge : Surface.hairline)
                        .offset(y: pressed ? 0 : Space.xs) // grid: ok the edge it presses into
                    shape.fill(isSelected ? Surface.hero : Surface.card)
                    shape.strokeBorder(isSelected ? Palette.accent : Surface.hairline, lineWidth: 2)
                }
            }
            .offset(y: pressed ? Space.xs : 0) // grid: ok pressing down
            .padding(.bottom, Space.xs)
            .contentShape(shape)
            .animation(Motion.press, value: pressed)
            .animation(Motion.quick, value: isSelected)
    }
}

/// Honey drops raining down once, for the end of the tour.
struct HoneyConfetti: View {
    @State private var fallen = false

    var body: some View {
        GeometryReader { proxy in
            ForEach(0..<28, id: \.self) { index in
                let size = Space.sm + CGFloat(index % 4) * Space.xs
                DropletShape()
                    .fill([Palette.accent, Surface.heat(2), MascotPalette.shade, MascotPalette.shine][index % 4])
                    .frame(width: size, height: size * 1.15)
                    .rotationEffect(.degrees(fallen ? Double((index % 2 == 0 ? 1 : -1) * (120 + index * 13)) : 0))
                    .position(x: proxy.size.width * CGFloat((index * 37) % 100) / 100, // grid: ok falling confetti
                              y: fallen ? proxy.size.height + Space.section : -Space.section)
                    .animation(Motion.fall(index), value: fallen)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { if !Motion.reduceMotion && !Snapshot.isRunning { fallen = true } }
    }
}

/// A kind of dictionary as a small solid tag: Translations, Frequency, Pronunciation.
struct KindTag: View {
    let title: String
    let color: Color

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, Space.sm)
            .padding(.vertical, Space.xs / 2)
            .background(color, in: .rounded(Radius.xs))
    }
}
