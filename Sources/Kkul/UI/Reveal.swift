import SwiftUI

/// How far along a reveal is: 0 hidden (blurred, faded, a little low), 1 in place.
struct RevealEffect: ViewModifier, Animatable {
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        content
            .opacity(progress)
            .blur(radius: (1 - progress) * Self.blur)
            .offset(y: (1 - progress) * Self.rise) // grid: ok an animation in flight, at rest it is 0
    }

    private static let blur: CGFloat = 6
    private static let rise: CGFloat = 8
}

extension View {
    /// Reveals this view (blur-fade, rising) the first time it shows for `key` and when `key`
    /// changes, `index` rows after the first, so rows reveal one after another, a beat apart.
    /// A row that scrolls back into view doesn't. `onShow`: again whenever its page comes back
    /// into view (Stats, Review). `after`: wait this long first (the Find Words sweep).
    /// Never in the window's first moment, in snapshots, or under Reduce Motion (a fade there).
    ///   ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in RowView(row).reveal(index: i, key: text.id) }
    func reveal(index: Int = 0, key: some Hashable, after: TimeInterval = 0, onShow: Bool = false, enabled: Bool = true) -> some View {
        modifier(Reveal(index: index, key: AnyHashable(key), after: after, onShow: onShow, enabled: enabled))
    }
}

private struct Reveal: ViewModifier {
    let index: Int
    let key: AnyHashable
    let after: TimeInterval
    let onShow: Bool
    let enabled: Bool
    @Environment(\.isActivePage) private var isActive
    @State private var plays = 0

    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: 1.0, trigger: plays) { view, progress in
                view.modifier(RevealEffect(progress: progress))
            } keyframes: { _ in
                // Hidden at once, a wait for its turn, then into place. It ends where it rests.
                MoveKeyframe(0.0)
                LinearKeyframe(0.0, duration: after + Double(min(index, Motion.Beat.revealCap)) * Motion.Beat.revealStagger)
                LinearKeyframe(1.0, duration: Motion.reduceMotion ? 0.15 : Motion.Beat.reveal,
                               timingCurve: .bezier(startControlPoint: UnitPoint(x: 0.22, y: 1),
                                                    endControlPoint: UnitPoint(x: 0.36, y: 1)))
            }
            .onAppear { if RevealLedger.firstTime(key, index) { play() } }
            .onChange(of: isActive) { _, active in if active && onShow { play() } }
            .onChange(of: key) { _ = RevealLedger.firstTime(key, index); play() }
    }

    private func play() {
        guard enabled, isActive, !Snapshot.isRunning, Motion.pastLaunch, index <= Motion.Beat.revealCap * 2 else { return }
        plays += 1
    }
}

/// Which rows have revealed for which key, so a row rebuilt by scrolling stays put.
@MainActor
private enum RevealLedger {
    private static var seen: Set<[AnyHashable]> = []

    static func firstTime(_ key: AnyHashable, _ index: Int) -> Bool {
        seen.insert([key, index]).inserted
    }
}
