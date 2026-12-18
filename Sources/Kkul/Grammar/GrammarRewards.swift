import SwiftUI

// Small grammar moments (owner's picks, 2026-11-21): 4.2 B a mark pops and a
// honey ring ripples out, 4.3 B + A a lesson's ring closes and glows and the
// proud drop says "Lesson done", 4.4 B the known count rolls over a honey bar.

/// A grammar status icon (New, Learning, Known) that pops and sends out a
/// honey ripple when the status changes. Never on first layout.
struct GrammarMarkIcon: View {
    let status: GrammarStatus

    var body: some View {
        let accent = Palette.accent
        Image(systemName: status.symbol)
            .foregroundStyle(status == .new ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.tint))
            .keyframeAnimator(initialValue: Pop(), trigger: Motion.reduceMotion ? .new : status) { icon, pop in
                icon
                    .scaleEffect(pop.scale)
                    .background {
                        Circle()
                            .strokeBorder(accent, lineWidth: 2)
                            .scaleEffect(pop.ring)
                            .opacity(pop.ringOpacity)
                    }
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    CubicKeyframe(0.6, duration: 0.01)
                    SpringKeyframe(1.2, duration: Motion.Beat.pop * 0.6)
                    CubicKeyframe(1, duration: Motion.Beat.pop * 0.4)
                }
                KeyframeTrack(\.ring) {
                    LinearKeyframe(0.8, duration: 0.01)
                    CubicKeyframe(2.2, duration: Motion.Beat.ripple)
                }
                KeyframeTrack(\.ringOpacity) {
                    LinearKeyframe(0.9, duration: 0.01)
                    CubicKeyframe(0, duration: Motion.Beat.ripple)
                }
            }
    }

    struct Pop {
        var scale: CGFloat = 1
        var ring: CGFloat = 0.8
        var ringOpacity: Double = 0
    }
}

/// A lesson header's progress: a small honey ring with "2/3". When the last
/// point becomes Known the ring closes and glows once, and the proud honey
/// drop pops in with "Lesson done" for a moment.
struct LessonProgress: View {
    let known: Int
    let total: Int
    @State private var celebrating = false
    @State private var glow = 0

    var body: some View {
        let done = total > 0 && known == total
        let accent = Palette.accent
        HStack(spacing: Space.xs + 2) {
            if celebrating {
                HStack(spacing: Space.xs) {
                    HoneyDrop(mood: .proud, trigger: glow)
                        .frame(width: Self.mascot, height: Self.mascot)
                    Text("Lesson done")
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle(Palette.onAccent)
                .padding(.leading, Space.xs / 2)
                .padding(.trailing, Space.sm)
                .padding(.vertical, 1)
                .background(Palette.accent, in: Capsule())
                .transition(.scale(scale: 0.4, anchor: .trailing).combined(with: .opacity))
            }
            ZStack {
                Circle().stroke(Surface.hairline, lineWidth: Self.line)
                Circle()
                    .trim(from: 0, to: total == 0 ? 0 : CGFloat(known) / CGFloat(total))
                    .stroke(Palette.accent, style: StrokeStyle(lineWidth: Self.line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(Motion.ui, value: known)
            }
            .frame(width: Self.ring, height: Self.ring)
            .keyframeAnimator(initialValue: 0.0, trigger: glow) { ring, glow in
                ring.background {
                    Circle()
                        .fill(accent.opacity(0.35 * (1 - glow)))
                        .scaleEffect(1 + glow)
                        .opacity(glow == 0 ? 0 : 1)
                }
            } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(0.01, duration: 0.01)
                    CubicKeyframe(1, duration: Motion.Beat.ripple)
                    LinearKeyframe(0, duration: 0.01)
                }
            }
            Text("\(known)/\(total)")
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(known)))
                .animation(Motion.numberRoll, value: known)
                .fontWeight(done ? .semibold : .regular)
        }
        .onChange(of: known) { old, new in
            guard new == total, old < total, total > 0, !Motion.reduceMotion else { return }
            Task {
                // The ring closes first, then glows, then the drop cheers.
                try? await Task.sleep(for: .seconds(Motion.Beat.ripple * 0.8))
                glow += 1
                withAnimation(Motion.celebrate) { celebrating = true }
                try? await Task.sleep(for: .seconds(Motion.Beat.linger))
                withAnimation(Motion.dismiss) { celebrating = false }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(done ? "Lesson done, \(known) of \(total) known" : "\(known) of \(total) known")
    }

    private static let ring: CGFloat = 12
    private static let line: CGFloat = 2
    private static let mascot: CGFloat = 16
}

/// "7 of 116 known": the number rolls and a thin honey bar shows how much of
/// the list you know.
struct KnownCounter: View {
    let known: Int
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("\(known) of \(total) known")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(known)))
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Surface.hairline)
                    Capsule()
                        .fill(Palette.accent)
                        .frame(width: total == 0 ? 0 : max(known > 0 ? Self.height : 0, proxy.size.width * CGFloat(known) / CGFloat(total)))
                }
            }
            .frame(height: Self.height)
            .accessibilityHidden(true)
        }
        .animation(Motion.numberRoll, value: known)
        .accessibilityElement(children: .combine)
    }

    private static let height: CGFloat = 4
}
