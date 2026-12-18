import AppKit
import SwiftUI

/// Every animation in Kkul. Fun but quick: a reward never makes people wait.
/// Under Reduce Motion, movement becomes a short fade and loops stop.
///   withAnimation(Motion.ui) { ... }     .animation(Motion.quick, value: x)
@MainActor
enum Motion {
    /// Hover fills coming and going.
    static var hover: Animation { pick(.easeOut(duration: 0.12)) }
    /// Presses and small flips, like ticking a word.
    static var quick: Animation { pick(.snappy(duration: 0.18)) }
    /// Most UI changes: a section opening, a value changing.
    static var ui: Animation { pick(.smooth(duration: 0.25)) }
    /// Selection moving through a live list.
    static var select: Animation { pick(.snappy(duration: 0.15)) }
    /// Something new arriving: a card, a panel, a word list.
    static var appear: Animation { pick(.spring(duration: 0.35, bounce: 0.18)) }
    /// Something leaving. Faster than it came.
    static var dismiss: Animation { pick(.easeIn(duration: 0.15)) }
    /// Scrolling to a spot.
    static var glide: Animation { pick(.smooth(duration: 0.4)) }
    /// A counter ticking up, like words added to Anki.
    static var numberRoll: Animation { pick(.smooth(duration: 0.4)) }
    /// Rows inserted or removed.
    static var listChange: Animation { pick(.snappy(duration: 0.22)) }
    /// A reward: a bouncy pop when a card goes to Anki or a grammar point is marked.
    static var celebrate: Animation { pick(.spring(duration: 0.45, bounce: 0.45)) }
    /// A slow loop, like a waiting dot. nil under Reduce Motion: don't loop.
    static var pulse: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 1.1).repeatForever(autoreverses: true)
    }

    /// A small spinner, like the honey ring while Kkul looks for Anki. nil under Reduce Motion.
    static var spin: Animation? {
        reduceMotion ? nil : .linear(duration: 0.8).repeatForever(autoreverses: false)
    }
    /// The mascot breathing on an empty page. nil under Reduce Motion.
    static var breathe: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 1.8).repeatForever(autoreverses: true)
    }
    /// A check mark drawing itself like a pen stroke.
    static var draw: Animation { pick(.easeOut(duration: Beat.draw)) }
    /// A honey drop falling into the Add to Anki jar (accelerates, like a drip).
    static var drip: Animation { pick(.timingCurve(0.5, 0, 0.75, 0.4, duration: Beat.drip)) }
    /// The honey sweep over the text after Find Words.
    static var sweep: Animation { pick(.easeInOut(duration: Beat.sweep)) }
    /// The honey sweep over the tour's demo sentence (slower than Find Words', so you see it).
    static var tourSweep: Animation { pick(.easeInOut(duration: 0.9)) }
    /// The drop typing its words into a speech bubble, per character.
    static let typeTick: Duration = .milliseconds(22)
    /// The Stats grid sliding to the next category, and the tour's steps.
    static var slide: Animation { pick(.smooth(duration: 0.3)) }
    /// The tab pill stretching like honey toward the new tab.
    static var stretch: Animation { pick(.spring(duration: Beat.stretch, bounce: 0.3)) }

    /// A chunky tour button pressing into its edge (`.pressable`).
    static var press: Animation { pick(.easeOut(duration: 0.08)) }
    /// The drop landing on the tour's first screen: a big, bouncy arrival.
    static var land: Animation { pick(.spring(duration: 0.6, bounce: 0.4)) }
    /// The tour's flash card turning over.
    static var flip: Animation { pick(.spring(duration: 0.7, bounce: 0.2)) }
    /// One honey drop of the tour's confetti falling: each drop at its own pace and moment.
    static func fall(_ index: Int) -> Animation {
        pick(.easeIn(duration: 1.6 + Double(index % 5) * 0.35).delay(Double(index % 7) * 0.18))
    }

    /// Content arriving: it fades in from a soft blur, rising a few points (Animate UI's blur-fade).
    static var reveal: Animation { pick(.timingCurve(0.22, 1, 0.36, 1, duration: Beat.reveal)) }
    /// The same, as a transition for a view that's inserted (the lesson panel, search results).
    static var revealTransition: AnyTransition {
        reduceMotion ? .opacity : .modifier(active: RevealEffect(progress: 0), identity: RevealEffect(progress: 1))
    }

    /// When Kkul started: nothing reveals in its first moment, so the window opens still.
    static let launched = Date()
    static var pastLaunch: Bool { Date().timeIntervalSince(launched) > 1 }

    /// Timings for keyframe animations (squish, pop, ripple, hop) and staggers.
    /// Keyframes don't run under Reduce Motion: check `reduceMotion` first.
    enum Beat {
        /// A checkbox dipping and springing back.
        static let squish: TimeInterval = 0.28
        static let draw: TimeInterval = 0.18
        /// An icon popping, like a grammar mark changing.
        static let pop: TimeInterval = 0.3
        /// A honey ring rippling out once.
        static let ripple: TimeInterval = 0.45
        /// A tab icon's little hop.
        static let hop: TimeInterval = 0.3
        static let drip: TimeInterval = 0.38
        /// Between drops, and between checks landing in a wave.
        static let stagger: TimeInterval = 0.06
        static let sweep: TimeInterval = 0.35
        static let stretch: TimeInterval = 0.26
        /// The mascot's bounce, wiggle, or wake.
        static let react: TimeInterval = 0.45
        /// Kkul walking on along the trail: a crouch, one hop, the landing squash, and the
        /// pause on the trail before he sets off.
        static let walkCrouch: TimeInterval = 0.22
        static let walkHop: TimeInterval = 0.3
        static let walkLand: TimeInterval = 0.28
        static let walkWait: TimeInterval = 0.5
        /// Kkul standing on a stamp he just pressed, and the trail gliding on to the next region.
        static let stampHold: TimeInterval = 0.7
        static let regionGlide: TimeInterval = 0.7
        /// Content revealing, and the gap between rows revealing one after another. Only the
        /// first `revealCap` rows wait their turn, so a long list never keeps you waiting.
        static let reveal: TimeInterval = 0.42
        static let revealStagger: TimeInterval = 0.04
        static let revealCap = 8
        /// How long a reward note (Lesson done, the full jar) stays before it settles.
        static let linger: TimeInterval = 2.4
    }

    /// Read once and kept up to date: views ask for it on every update, and asking
    /// NSWorkspace each time is a cross-process settings lookup.
    static var reduceMotion: Bool { ReduceMotionSetting.shared.isOn }

    private static func pick(_ animation: Animation) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.15) : animation
    }
}

/// The system's Reduce Motion setting, cached and refreshed when it changes.
@MainActor
private final class ReduceMotionSetting {
    static let shared = ReduceMotionSetting()
    private(set) var isOn = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

    private init() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated {
                ReduceMotionSetting.shared.isOn = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            }
        }
    }
}
