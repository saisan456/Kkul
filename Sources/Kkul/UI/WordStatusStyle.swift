import KkulKit
import SwiftUI

/// How a word's status looks (S-039, owner's picks on the style board 2026-11-22: "Warm honey"
/// colors, "Underline" marks on everything but Known, "Chip" on rows, a stage bar for the score).
/// The colors are data, like the Stats grid: the same with every accent.
extension WordKnowledge {
    /// The status color: deep orange New, honey Seen, pale honey Learning, soft green Known.
    var color: Color {
        switch self {
        case .new: Color(light: 0xC2410C, dark: 0xFF8A5C)
        case .seen: Color(light: 0xE08A00, dark: 0xFFB02E)
        case .learning: Color(light: 0xF5B640, dark: 0xFFD27A)
        case .known: Color(light: 0x8FB86A, dark: 0x9CCB7A)
        case .ignored: Color(nsColor: .tertiaryLabelColor)
        }
    }

    var title: String {
        switch self {
        case .new: "New"
        case .seen: "Seen"
        case .learning: "Learning"
        case .known: "Known"
        case .ignored: "Ignored"
        }
    }

    /// What the status means, for hover help.
    var meaning: String {
        switch self {
        case .new: "New: you haven't met this word before"
        case .seen: "Seen: you've met it in a text or a lookup"
        case .learning: "Learning: it's in your Anki deck"
        case .known: "Known: you marked it as known"
        case .ignored: "Ignored: left out of colors and the score"
        }
    }

    /// Underlined in text: everything but Known (and Ignored, which never shows).
    var isMarkedInText: Bool { self == .new || self == .seen || self == .learning }
}

/// The status as a small labeled chip, so it never rests on color alone.
struct StatusChip: View {
    let state: WordKnowledge
    @Environment(\.colorScheme) private var scheme
    @Environment(\.onHoneySelection) private var onHoney

    var body: some View {
        Text(state.title)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, Space.sm)
            .padding(.vertical, Space.xs / 4)
            .foregroundStyle(foreground)
            .background(fill, in: Capsule())
            .overlay { Capsule().strokeBorder(stroke, lineWidth: 1) }
            .help(state.meaning)
            .accessibilityLabel(state.title)
    }

    private var foreground: AnyShapeStyle {
        if state == .ignored { return AnyShapeStyle(onHoney ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(.secondary)) }
        if onHoney { return AnyShapeStyle(Palette.onAccent) }
        return scheme == .dark ? AnyShapeStyle(state.color) : AnyShapeStyle(Palette.ink)
    }

    private var fill: Color {
        if state == .ignored { return onHoney ? .clear : Surface.hover }
        return onHoney ? Palette.onAccent.opacity(0.18) : state.color.opacity(0.22)
    }

    private var stroke: Color {
        if state == .ignored { return onHoney ? Palette.onAccent.opacity(0.4) : .clear }
        return onHoney ? Palette.onAccent.opacity(0.4) : state.color.opacity(0.5)
    }
}

/// A word's marks in text, drawn by `StatusUnderlines`: its status line (nil for Known and
/// Ignored, which stay plain) and, for the selected word, a honey highlight behind it.
struct StatusUnderline: TextAttribute {
    let state: WordKnowledge?
    var selected = false

    init(state: WordKnowledge?, selected: Bool = false) {
        self.state = state
        self.selected = selected
    }
}

/// Draws a solid bar under each marked word: thicker than a font underline, so the colors read.
struct StatusUnderlines: TextRenderer {
    static let thickness: CGFloat = 2.5 // grid: ok, a stroke, not layout
    /// The honey highlight behind the selected word (owner's pick "Honey highlight", 2026-11-22).
    static var selectedFill: Color { Palette.accent.opacity(0.42) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            for run in line {
                if let mark = run[StatusUnderline.self] {
                    let bounds = run.typographicBounds
                    if mark.selected {
                        // The selected word: a honey highlight, like the selected row.
                        let fill = bounds.rect.insetBy(dx: -Self.thickness, dy: -Self.thickness / 2)
                        context.fill(Path(roundedRect: fill, cornerRadius: Radius.xs / 2), with: .color(Self.selectedFill))
                    }
                    if let state = mark.state {
                        let rect = CGRect(x: bounds.rect.minX, y: bounds.origin.y + bounds.descent * 0.5,
                                          width: bounds.width, height: Self.thickness)
                        context.fill(Path(roundedRect: rect, cornerRadius: Self.thickness / 2), with: .color(state.color))
                    }
                }
                context.draw(run)
            }
        }
    }
}

/// The comprehension score as a bar of every stage, most known first, then the percent you
/// understand (Known and Learning) and how many words are new to you. Ignored words aren't in it.
struct StageBar: View {
    let score: Comprehension
    /// How much fits: the bar, the percent and "to learn"; the bar and the percent; the percent.
    var detail = Detail.full
    enum Detail { case full, bar, percent }
    static let size = CGSize(width: 120, height: 8)

    var body: some View {
        if let percent = score.percent {
            HStack(spacing: Space.sm) {
                if detail != .percent { bar }
                Text("\(percent)%")
                    .font(.callout.weight(.semibold))
                    .monospacedDigit()
                if score.newLemmas > 0, detail == .full {
                    Text(score.newLemmas == 1 ? "1 to learn" : "\(score.newLemmas) to learn")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .fixedSize()
            .help(help(percent))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(help(percent))
        }
    }

    private var bar: some View {
                HStack(spacing: 1) {
                    ForEach(score.shares, id: \.stage) { share in
                        share.stage.color
                            .frame(width: max(2, Self.size.width * CGFloat(share.percent) / 100))
                    }
                }
                .frame(width: Self.size.width, height: Self.size.height, alignment: .leading)
                .background(Surface.hover)
                .clipShape(Capsule())
    }

    private func help(_ percent: Int) -> String {
        let parts = score.shares.map { "\($0.stage.title) \($0.percent)%" }.joined(separator: " · ")
        return "You understand \(percent)% of this text (Known and Learning words). \(parts)"
    }
}

/// The score at the top of Mine's text column (owner's pick "Score card", 2026-11-22): the
/// percent you understand and how many words are left to learn, a full-width bar of every
/// stage, and each stage's share underneath, so nothing needs hovering.
struct ScoreCard: View {
    let score: Comprehension

    var body: some View {
        if let percent = score.percent {
            VStack(alignment: .leading, spacing: Space.sm) {
                HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
                    Text("\(percent)%")
                        .font(.title3.weight(.semibold))
                        .monospacedDigit()
                    Text(score.newLemmas == 0 ? "understood" : score.newLemmas == 1 ? "understood · 1 to learn" : "understood · \(score.newLemmas) to learn")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                GeometryReader { proxy in
                    HStack(spacing: 1) {
                        ForEach(score.shares, id: \.stage) { share in
                            share.stage.color
                                .frame(width: max(2, (proxy.size.width - CGFloat(score.shares.count - 1)) * CGFloat(share.percent) / 100))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: Space.sm + Space.xs / 2)
                .background(Surface.hover)
                .clipShape(Capsule())
                HStack(spacing: Space.md) {
                    ForEach(score.shares, id: \.stage) { share in
                        HStack(spacing: Space.xs) {
                            Circle().fill(share.stage.color).frame(width: Layout.dot, height: Layout.dot)
                            Text("\(share.stage.title) \(share.percent)%")
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(Space.md)
            .card()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("You understand \(percent)% of this text. " + score.shares.map { "\($0.stage.title) \($0.percent)%" }.joined(separator: ", "))
        }
    }
}
