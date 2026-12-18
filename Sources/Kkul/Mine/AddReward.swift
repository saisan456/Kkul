import SwiftUI

// The Add to Anki reward (owner's pick, 2026-11-21: "2B Drip into the jar"
// with "2D Mascot cheer"). Press Add: a honey drop falls from each ticked
// word into the button, and the button fills with honey as the cards are
// made, so the jar is the real progress. When it's done the jar pops full,
// the checks land in a wave, and the honey drop tells you how many words
// went in. Nothing here blocks input.

/// Where the ticks and the Add button are on screen, in window coordinates.
/// A plain store, not observed: rows write it as they scroll, nothing redraws.
@MainActor
final class DripFrames {
    static let shared = DripFrames()
    var ticks: [UUID: CGRect] = [:]
    var jar: CGRect = .zero
}

/// The falling drops, drawn over the word list. Never takes clicks.
struct DripLayer: View {
    @Environment(AppModel.self) private var model
    @State private var drops: [Drop] = []

    struct Drop: Identifiable {
        let id = UUID()
        let from: CGPoint
        let to: CGPoint
        let delay: Double
    }

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .global).origin
            ZStack(alignment: .topLeading) {
                ForEach(drops) { drop in
                    FallingDrop(drop: drop, origin: origin) { drops.removeAll { $0.id == drop.id } }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .onChange(of: model.dripTrigger) {
                guard !Motion.reduceMotion else { return }
                drops = makeDrops(within: proxy.frame(in: .global))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// One drop per ticked word on screen, at most a dozen, 70 ms apart.
    private func makeDrops(within bounds: CGRect) -> [Drop] {
        let jar = DripFrames.shared.jar
        guard jar != .zero else { return [] }
        let target = CGPoint(x: jar.midX, y: jar.midY)
        let starts = model.wordsToAdd.compactMap { DripFrames.shared.ticks[$0.uid] }
            .filter { bounds.contains(CGPoint(x: $0.midX, y: $0.midY)) }
            .prefix(Self.maxDrops)
        return starts.enumerated().map { index, tick in
            Drop(from: CGPoint(x: tick.midX, y: tick.midY), to: target, delay: Double(index) * Motion.Beat.stagger)
        }
    }

    private static let maxDrops = 12
}

private struct FallingDrop: View {
    let drop: DripLayer.Drop
    let origin: CGPoint
    let done: () -> Void
    @State private var fell = false

    var body: some View {
        let point = fell ? drop.to : drop.from
        DropletShape()
            .fill(MascotPalette.body)
            .overlay(DropletShape().stroke(MascotPalette.shade, lineWidth: 1))
            .frame(width: Self.width, height: Self.height)
            .scaleEffect(fell ? 0.5 : 1)
            .position(x: point.x - origin.x, y: point.y - origin.y) // grid: ok a falling drop follows real screen points
            .onAppear {
                withAnimation(Motion.drip.delay(drop.delay)) {
                    fell = true
                } completion: {
                    done()
                }
            }
    }

    private static let width: CGFloat = 10
    private static let height: CGFloat = 12
}

/// The Add button while cards are being made: a jar that fills with honey
/// from the bottom as each card goes in, then pops when it's full.
struct HoneyJar: View {
    let title: String
    /// 0 to 1.
    let fill: Double
    /// Bump to pop the jar (when it's full).
    let popTrigger: Int

    var body: some View {
        Text(title)
            .font(.body.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(Palette.onAccent)
            .padding(.horizontal, Space.lg)
            .frame(minHeight: Layout.buttonHeight)
            .background {
                ZStack(alignment: .bottom) {
                    Capsule().fill(Surface.card)
                    GeometryReader { proxy in
                        Rectangle()
                            .fill(Palette.accent)
                            .frame(height: proxy.size.height * fill)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                    .clipShape(Capsule())
                    Capsule().strokeBorder(Surface.hairline, lineWidth: 1)
                }
            }
            .animation(Motion.ui, value: fill)
            .keyframeAnimator(initialValue: 1.0, trigger: Motion.reduceMotion ? 0 : popTrigger) { jar, scale in
                jar.scaleEffect(scale)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(0.92, duration: Motion.Beat.pop * 0.3)
                    SpringKeyframe(1.07, duration: Motion.Beat.pop * 0.4)
                    CubicKeyframe(1, duration: Motion.Beat.pop * 0.3)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(title)
    }
}

/// "Added 7 words to Korean::Kkul." with the happy honey drop. Just after an
/// add, the drop pops up and bounces and the number rolls up from 0.
struct AddedNote: View {
    @Environment(AppModel.self) private var model
    let summary: String
    @State private var shown = 0
    @State private var popped = false
    @State private var bounce = 0

    var body: some View {
        let count = model.lastAddedCount
        let lead = "Added \(count) "
        let partial = summary.contains("couldn't")
        HStack(spacing: Space.sm) {
            HoneyDrop(mood: partial ? .worried : .happy, reaction: partial ? .wiggle : .bounce, trigger: bounce)
                .frame(width: Self.mascot, height: Self.mascot)
                .scaleEffect(popped ? 1 : 0.01, anchor: .bottom)
            if summary.hasPrefix(lead) {
                HStack(spacing: Space.xs) {
                    Text("Added")
                    Text("\(shown)")
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(shown)))
                    Text(summary.dropFirst(lead.count))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .help(summary)
            } else {
                Text(summary)
            }
        }
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
        .onAppear { play(count: count) }
        .onChange(of: model.addCelebration) { play(count: model.lastAddedCount) }
    }

    private func play(count: Int) {
        // Only right after an add; reopening the page later shows it still.
        guard !model.justAdded.isEmpty, !Motion.reduceMotion else {
            shown = count
            popped = true
            return
        }
        shown = 0
        popped = false
        withAnimation(Motion.celebrate.delay(Motion.Beat.drip * 0.4)) { popped = true }
        withAnimation(Motion.numberRoll.delay(Motion.Beat.drip * 0.4)) { shown = count }
        Task {
            try? await Task.sleep(for: .seconds(Motion.Beat.drip))
            bounce += 1
        }
    }

    private static let mascot: CGFloat = 28
}
