import SwiftUI

/// Kkul's mascot: the sleepy honey drop from the app icon, with its puddle
/// (owner's pick "1A · Full icon", 2026-11-21). Flat cel shading, no shine
/// spot, no curl. Size it with `.frame`; it keeps its shape.
///
///     HoneyDrop(mood: .happy, reaction: .bounce, trigger: celebrations)
struct HoneyDrop: View {
    enum Mood: String, CaseIterable {
        /// Mine is empty, waiting for text.
        case sleepy
        /// Nothing selected yet.
        case awake
        /// Cards went into Anki.
        case happy
        /// Every word known, a lesson done.
        case proud
        /// Anki isn't open, an error.
        case worried
        /// Searching, no results.
        case searching
        /// No texts yet.
        case snoozing
    }

    enum Reaction {
        case bounce, wiggle, wake
    }

    var mood: Mood = .sleepy
    var reaction: Reaction = .bounce
    /// Change it to play the reaction once. Never plays on first layout.
    var trigger: Int = 0
    /// A slow breath, for empty pages. Off in rows and rewards.
    var breathes = false

    @State private var breathIn = false

    var body: some View {
        ZStack {
            DropPart(kind: .puddleOuter).fill(MascotPalette.shade)
            DropPart(kind: .puddleInner).fill(MascotPalette.body)
            figure
                .scaleEffect(x: breathIn ? 1.025 : 1, y: breathIn ? 0.975 : 1, anchor: .bottom)
                .animation(Motion.breathe, value: breathIn)
                .keyframeAnimator(initialValue: Pose(), trigger: Motion.reduceMotion ? 0 : trigger) { content, pose in
                    content
                        .scaleEffect(x: pose.scaleX, y: pose.scaleY, anchor: .bottom)
                        .rotationEffect(.degrees(pose.rotation), anchor: .bottom)
                        .offset(y: pose.lift) // grid: ok mascot drawing, in the icon's 100-unit space
                } keyframes: { _ in
                    keyframes
                }
            if mood == .proud {
                DropPart(kind: .sparkles).fill(MascotPalette.sparkle)
                    .opacity(breathIn ? 0.55 : 1)
                    .animation(Motion.breathe, value: breathIn)
            }
            if mood == .snoozing {
                DropPart(kind: .zzz).fill(MascotPalette.zzz)
                    .opacity(breathIn ? 0.35 : 1)
                    .animation(Motion.breathe, value: breathIn)
            }
        }
        .aspectRatio(DropPart.viewBox.width / DropPart.viewBox.height, contentMode: .fit)
        // The loop lives on the modifiers above, never in withAnimation: a
        // repeating transaction would leak into whatever appears with the drop
        // (the details panel's open and close looped and AppKit crashed).
        .onAppear {
            guard breathes, Motion.breathe != nil else { return }
            breathIn = true
        }
        .accessibilityElement()
        .accessibilityLabel("Honey drop, \(mood.rawValue)")
        .accessibilityHidden(true)
    }

    private var figure: some View {
        ZStack {
            DropPart(kind: .body).fill(MascotPalette.shade)
            DropPart(kind: .bodyLit).fill(MascotPalette.body)
            DropPart(kind: .shine).fill(MascotPalette.shine)
            if mood != .worried {
                DropPart(kind: .blush).fill(MascotPalette.blush)
            }
            ForEach(face, id: \.self) { part in
                DropPart(kind: part).fill(Palette.ink)
            }
        }
    }

    /// The eyes and mouth for this mood, each already a filled outline.
    private var face: [DropPart.Kind] {
        switch mood {
        case .sleepy, .snoozing: [.eyesClosed, .smile]
        case .awake: [.eyeDots, .smile]
        case .happy: [.eyesHappy, .mouthOpen]
        case .proud: [.eyesHappy, .smile]
        case .worried: [.eyeDots, .mouthWavy]
        case .searching: [.eyeDotsAside, .mouthO]
        }
    }

    // MARK: Reactions

    struct Pose {
        var lift: CGFloat = 0
        var scaleX: CGFloat = 1
        var scaleY: CGFloat = 1
        var rotation: Double = 0
    }

    /// Every reaction runs all four tracks; a track it doesn't use stays still.
    @KeyframesBuilder<Pose> private var keyframes: some Keyframes<Pose> {
        let t = Motion.Beat.react
        KeyframeTrack(\.scaleX) {
            for (value, share) in steps.scaleX { CubicKeyframe(value, duration: t * share) }
        }
        KeyframeTrack(\.scaleY) {
            for (value, share) in steps.scaleY { CubicKeyframe(value, duration: t * share) }
        }
        KeyframeTrack(\.lift) {
            for (value, share) in steps.lift { CubicKeyframe(value, duration: t * share) }
        }
        KeyframeTrack(\.rotation) {
            for (value, share) in steps.rotation { CubicKeyframe(Double(value), duration: t * share) }
        }
    }

    /// Each track as (value, share of the reaction's time).
    private var steps: (scaleX: [(CGFloat, Double)], scaleY: [(CGFloat, Double)], lift: [(CGFloat, Double)], rotation: [(CGFloat, Double)]) {
        let still: [(CGFloat, Double)] = [(1, 1)]
        let level: [(CGFloat, Double)] = [(0, 1)]
        switch reaction {
        case .bounce:
            return ([(1.12, 0.18), (0.92, 0.27), (1.08, 0.25), (0.98, 0.15), (1, 0.15)],
                    [(0.86, 0.18), (1.1, 0.27), (0.92, 0.25), (1.03, 0.15), (1, 0.15)],
                    [(0, 0.18), (-Self.liftHeight, 0.27), (0, 0.25), (0, 0.3)],
                    level)
        case .wiggle:
            return (still, still, level, [(-7, 0.2), (6, 0.25), (-3, 0.25), (0, 0.3)])
        case .wake:
            return ([(0.94, 0.25), (1.04, 0.25), (1, 0.5)], [(1.08, 0.25), (0.97, 0.25), (1, 0.5)], level, level)
        }
    }

    /// How high a bounce goes, in points. Small: the mascot is small.
    private static let liftHeight: CGFloat = 5
}

/// One part of the drop, drawn in the icon's 100-unit space and scaled to fit.
/// Strokes are turned into outlines so they scale with the drop.
struct DropPart: Shape {
    enum Kind: Hashable {
        case puddleOuter, puddleInner, body, bodyLit, shine, blush
        case eyesClosed, eyesHappy, eyeDots, eyeDotsAside
        case smile, mouthOpen, mouthWavy, mouthO
        case sparkles, zzz
    }

    let kind: Kind
    /// The icon's view box with the puddle (x 2 to 98, y 6 to 98).
    static let viewBox = CGRect(x: 2, y: 6, width: 96, height: 92)

    func path(in rect: CGRect) -> Path {
        let box = Self.viewBox
        let scale = min(rect.width / box.width, rect.height / box.height)
        let dx = rect.midX - box.midX * scale
        let dy = rect.midY - box.midY * scale
        return unitPath.applying(CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: dx, ty: dy))
    }

    private var unitPath: Path {
        switch kind {
        case .puddleOuter: Path(ellipseIn: CGRect(x: 10, y: 76, width: 80, height: 18)) // grid: ok mascot drawing, in the icon's 100-unit space
        case .puddleInner: Path(ellipseIn: CGRect(x: 13, y: 77.5, width: 68, height: 12))
        case .body: Self.drop(dx: 0, dy: 0)
        // The lit side: the drop moved up and left, kept inside the drop, so
        // the shade shows as a crescent on the right and bottom.
        case .bodyLit: Self.drop(dx: -4, dy: -3).intersection(Self.drop(dx: 0, dy: 0))
        case .shine:
            Path { p in
                p.move(to: CGPoint(x: 38, y: 30))
                p.addCurve(to: CGPoint(x: 58, y: 26), control1: CGPoint(x: 44, y: 22), control2: CGPoint(x: 54, y: 21))
                p.addCurve(to: CGPoint(x: 40, y: 38), control1: CGPoint(x: 52, y: 26), control2: CGPoint(x: 44, y: 30))
                p.closeSubpath()
            }
        case .blush:
            Path { p in
                p.addEllipse(in: CGRect(x: 28.4, y: 67.2, width: 9.2, height: 5.6)) // grid: ok mascot drawing, in the icon's 100-unit space
                p.addEllipse(in: CGRect(x: 62.4, y: 67.2, width: 9.2, height: 5.6)) // grid: ok mascot drawing, in the icon's 100-unit space
            }
        case .eyesClosed:
            Self.stroke(width: 3) { p in // grid: ok mascot drawing, in the icon's 100-unit space
                for x in [35.0, 54.0] {
                    p.move(to: CGPoint(x: x, y: 62))
                    p.addQuadCurve(to: CGPoint(x: x + 11, y: 62), control: CGPoint(x: x + 5.5, y: 65.3))
                }
            }
        case .eyesHappy:
            Self.stroke(width: 3) { p in // grid: ok mascot drawing, in the icon's 100-unit space
                for x in [35.0, 54.0] {
                    p.move(to: CGPoint(x: x, y: 64))
                    p.addQuadCurve(to: CGPoint(x: x + 11, y: 64), control: CGPoint(x: x + 5.5, y: 58))
                }
            }
        case .eyeDots: Self.eyes(left: 40.5, right: 59.5, y: 62)
        case .eyeDotsAside: Self.eyes(left: 44, right: 63, y: 61)
        case .smile:
            Self.stroke(width: 2.6) { p in // grid: ok mascot drawing, in the icon's 100-unit space
                p.move(to: CGPoint(x: 46.2, y: 71))
                p.addQuadCurve(to: CGPoint(x: 53.8, y: 71), control: CGPoint(x: 50, y: 74.4))
            }
        case .mouthOpen:
            Path { p in
                p.move(to: CGPoint(x: 44, y: 69.5))
                p.addQuadCurve(to: CGPoint(x: 56, y: 69.5), control: CGPoint(x: 50, y: 79))
                p.closeSubpath()
            }
            .strokedPath(StrokeStyle(lineWidth: 1.5, lineJoin: .round)) // grid: ok mascot drawing, in the icon's 100-unit space
            .union(Path { p in
                p.move(to: CGPoint(x: 44, y: 69.5))
                p.addQuadCurve(to: CGPoint(x: 56, y: 69.5), control: CGPoint(x: 50, y: 79))
                p.closeSubpath()
            })
        case .mouthWavy:
            Self.stroke(width: 2.4) { p in // grid: ok mascot drawing, in the icon's 100-unit space
                p.move(to: CGPoint(x: 44.5, y: 72.5))
                p.addQuadCurve(to: CGPoint(x: 50, y: 72.5), control: CGPoint(x: 47.25, y: 69.9))
                p.addQuadCurve(to: CGPoint(x: 55.5, y: 72.5), control: CGPoint(x: 52.75, y: 75.1))
            }
        case .mouthO: Path(ellipseIn: CGRect(x: 49.2, y: 69.8, width: 4.6, height: 5.4)) // grid: ok mascot drawing, in the icon's 100-unit space
        case .sparkles:
            Path { p in
                Self.star(&p, x: 14, y: 32, long: 8, short: 2)
                Self.star(&p, x: 86, y: 20, long: 6, short: 1.5)
                Self.star(&p, x: 90, y: 50, long: 4, short: 1)
            }
        case .zzz:
            Self.stroke(width: 2.4) { p in // grid: ok mascot drawing, in the icon's 100-unit space
                Self.zee(&p, x: 72, y: 13, size: 8)
                Self.zee(&p, x: 82, y: 5, size: 6)
            }
        }
    }

    /// The drop: a round bottom (r 31 around 50,55) rising to a soft tip at 50,15.
    private static func drop(dx: CGFloat, dy: CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: 50, y: 15))
            p.addCurve(to: CGPoint(x: 75.42, y: 40.56), control1: CGPoint(x: 55, y: 15.6), control2: CGPoint(x: 67.05, y: 26.5))
            p.addCurve(to: CGPoint(x: 81, y: 55), control1: CGPoint(x: 79.6, y: 47.59), control2: CGPoint(x: 81, y: 48.59))
            p.addArc(center: CGPoint(x: 50, y: 55), radius: 31, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
            p.addCurve(to: CGPoint(x: 24.58, y: 40.56), control1: CGPoint(x: 19, y: 48.59), control2: CGPoint(x: 20.4, y: 47.59))
            p.addCurve(to: CGPoint(x: 50, y: 15), control1: CGPoint(x: 32.95, y: 26.5), control2: CGPoint(x: 45, y: 15.6))
            p.closeSubpath()
        }
        .applying(CGAffineTransform(translationX: dx, y: dy))
    }

    private static func stroke(width: CGFloat, _ build: (inout Path) -> Void) -> Path {
        var p = Path()
        build(&p)
        return p.strokedPath(StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    private static func eyes(left: CGFloat, right: CGFloat, y: CGFloat) -> Path {
        Path { p in
            p.addEllipse(in: CGRect(x: left - 3.3, y: y - 4.1, width: 6.6, height: 8.2)) // grid: ok mascot drawing, in the icon's 100-unit space
            p.addEllipse(in: CGRect(x: right - 3.3, y: y - 4.1, width: 6.6, height: 8.2)) // grid: ok mascot drawing, in the icon's 100-unit space
        }
    }

    /// A four-point twinkle centered on x, y.
    private static func star(_ p: inout Path, x: CGFloat, y: CGFloat, long: CGFloat, short: CGFloat) {
        p.move(to: CGPoint(x: x, y: y - long))
        p.addLine(to: CGPoint(x: x + short, y: y - short))
        p.addLine(to: CGPoint(x: x + long * 0.75, y: y))
        p.addLine(to: CGPoint(x: x + short, y: y + short))
        p.addLine(to: CGPoint(x: x, y: y + long))
        p.addLine(to: CGPoint(x: x - short, y: y + short))
        p.addLine(to: CGPoint(x: x - long * 0.75, y: y))
        p.addLine(to: CGPoint(x: x - short, y: y - short))
        p.closeSubpath()
    }

    /// A small "z" with its top-left corner at x, y.
    private static func zee(_ p: inout Path, x: CGFloat, y: CGFloat, size: CGFloat) {
        p.move(to: CGPoint(x: x, y: y))
        p.addLine(to: CGPoint(x: x + size, y: y))
        p.addLine(to: CGPoint(x: x, y: y + size))
        p.addLine(to: CGPoint(x: x + size, y: y + size))
    }
}

/// The drop's outline alone, for honey drops that fly (Add to Anki).
struct DropletShape: Shape {
    func path(in rect: CGRect) -> Path {
        // The body spans x 19 to 81 and y 15 to 86 in the icon's space.
        let source = CGRect(x: 19, y: 15, width: 62, height: 71) // grid: ok mascot drawing, in the icon's 100-unit space
        return DropPart(kind: .body).path(in: DropPart.viewBox)
            .applying(CGAffineTransform(translationX: -source.minX, y: -source.minY))
            .applying(CGAffineTransform(scaleX: rect.width / source.width, y: rect.height / source.height))
            .applying(CGAffineTransform(translationX: rect.minX, y: rect.minY))
    }
}
