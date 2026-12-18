import AppKit
import KkulKit
import SwiftUI

// The grammar trail's art, drawn to the approved boards in Inspiration/grammar-trail (README:
// geometry and palettes). Numbers here are in the boards' own 680-point-wide space.

/// The trail's colors (README "Checkpoints"). Honey stays the same in both modes.
enum TrailPalette {
    static let honeyTop = Color(hex: 0xF7A21B)
    static let honeySide = Color(hex: 0xC46F00)
    static let onHoney = Color(hex: 0xFFF7E8)
    static let lockedTop = Color(light: 0xEBDCBF, dark: 0x463A50)
    static let lockedSide = Color(light: 0xCDB590, dark: 0x2F2639)
    static let lockedIcon = Color(light: 0xC4A97E, dark: 0x6E5D78)
    static let ring = Color(light: 0xE7CFA2, dark: 0x3A3046)
    static let bubble = Color(light: 0xFFF7E8, dark: 0x2A2338)
    static let bubbleText = Color(light: 0xB86A00, dark: 0xF5B23A)
    static let pressedTop = Color(light: 0x7A5236, dark: 0x8A6040)
    static let pressedSide = Color(light: 0x573A25, dark: 0x5E3F2A)
    static let pressedHollow = Color(hex: 0x2E1D10)
    static let shadow = Color(light: 0x6B4A22, dark: 0x0C0A16)
}

/// Where things sit on a region's art.
enum TrailGeometry {
    /// The boards' width; the trail column is drawn at this size.
    static let width: CGFloat = 680
    static let sceneHeight: CGFloat = 1400
    /// The repeatable ground strip under a scene.
    static let groundHeight: CGFloat = 660
    /// The first checkpoint's center, and the gap down to the next.
    static let firstY: CGFloat = 770
    static let step: CGFloat = 112
    /// Extra room above the checkpoint Kkul stands on, so his bubble clears the one before.
    static let kkulRoom: CGFloat = 40
    /// Checkpoints sway left and right like on the boards.
    static let sway: [CGFloat] = [340, 290, 270, 300, 350]
    /// Room under the stamp before the region ends.
    static let tail: CGFloat = 120

    /// A checkpoint's center. `kkul` is the index of the checkpoint Kkul stands on in this
    /// region, if he's here: it and everything after it move down to make room.
    static func center(_ index: Int, kkul: Int?) -> CGPoint {
        let room = kkul.map { index >= $0 ? kkulRoom : 0 } ?? 0
        return CGPoint(x: sway[index % sway.count], y: firstY + CGFloat(index) * step + room)
    }

    static func stampCenter(after count: Int, kkul: Int?) -> CGPoint {
        CGPoint(x: 340, y: firstY + CGFloat(count) * step + (kkul == nil ? 0 : kkulRoom) + 10)
    }

    /// A region tall enough for its checkpoints and stamp: the scene plus whole ground strips.
    static func strips(for count: Int, kkul: Int?) -> Int {
        let needed = stampCenter(after: count, kkul: kkul).y + tail
        return max(0, Int(((needed - sceneHeight) / groundHeight).rounded(.up)))
    }

    static func height(for count: Int, kkul: Int?) -> CGFloat {
        sceneHeight + CGFloat(strips(for: count, kkul: kkul)) * groundHeight
    }
}

/// The region pictures made by tools/trail/make-art.py, loaded once.
@MainActor
enum TrailImages {
    enum Kind: String { case scene, ground }
    private static var cache: [String: NSImage] = [:]

    static func image(_ region: TrailRegion, _ kind: Kind, dark: Bool) -> NSImage? {
        let name = "\(region.slug)-\(kind.rawValue)-\(dark ? "dark" : "light")"
        if let image = cache[name] { return image }
        guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Trail"),
              let image = NSImage(contentsOf: url) else { return nil }
        // Drawn at 2x: a board's points are half its pixels.
        let pixels = image.representations.first.map { CGFloat($0.pixelsWide) } ?? TrailGeometry.width * 2
        image.size = NSSize(width: pixels / 2, height: kind == .scene ? TrailGeometry.sceneHeight : TrailGeometry.groundHeight)
        cache[name] = image
        return image
    }

    /// How wide a region's art is: the 680 board, or wider where its scenery carries on to both sides.
    static func width(_ region: TrailRegion) -> CGFloat {
        image(region, .scene, dark: false)?.size.width ?? TrailGeometry.width
    }
}

/// A region's backdrop: its scene, then as many ground strips as its trail needs, at the art's own width.
struct TrailBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    let region: TrailRegion
    let strips: Int

    var body: some View {
        let dark = scheme == .dark
        let width = TrailImages.width(region)
        VStack(spacing: 0) {
            picture(TrailImages.image(region, .scene, dark: dark), width: width, height: TrailGeometry.sceneHeight)
            ForEach(0..<strips, id: \.self) { _ in
                picture(TrailImages.image(region, .ground, dark: dark), width: width, height: TrailGeometry.groundHeight)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func picture(_ image: NSImage?, width: CGFloat, height: CGFloat) -> some View {
        if let image {
            Image(nsImage: image).resizable().interpolation(.high)
                .frame(width: width, height: height)
        } else {
            Rectangle().fill(Surface.card).frame(width: width, height: height)
        }
    }
}

/// One checkpoint "cylinder", seen slightly from above. Drawn around its center in a
/// `size`-point square.
struct CheckpointShape: View {
    enum Look { case done, locked, stampLocked, stampDone }
    let look: Look

    static let size: CGFloat = 120

    var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let big = look == .stampLocked || look == .stampDone
            let rx: CGFloat = big ? 44 : 34, ry: CGFloat = big ? 37 : 29, depth: CGFloat = big ? 12 : 9
            let honey = look == .done || look == .stampDone
            let top = honey ? TrailPalette.honeyTop : TrailPalette.lockedTop
            let side = honey ? TrailPalette.honeySide : TrailPalette.lockedSide
            context.fill(Path(ellipseIn: oval(c.x + (big ? 6 : 5), c.y + (big ? 22 : 17), rx + 4, ry - 1)),
                         with: .color(TrailPalette.shadow.opacity(0.22)))
            context.fill(Path(ellipseIn: oval(c.x, c.y + depth, rx, ry)), with: .color(side))
            context.fill(Path(CGRect(x: c.x - rx, y: c.y, width: rx * 2, height: depth)), with: .color(side))
            context.fill(Path(ellipseIn: oval(c.x, c.y, rx, ry)), with: .color(top))
            let icon = honey ? TrailPalette.onHoney : TrailPalette.lockedIcon
            switch look {
            case .done:
                var check = Path()
                check.move(to: CGPoint(x: c.x - 12, y: c.y + 1))
                check.addLine(to: CGPoint(x: c.x - 4, y: c.y + 8))
                check.addLine(to: CGPoint(x: c.x + 11, y: c.y - 5))
                context.stroke(check, with: .color(icon), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)) // grid: ok board drawing, in the boards' own units
            case .locked:
                var hex = Path()
                for k in 0..<6 {
                    let a = Double(k) * .pi / 3 - .pi / 2
                    let p = CGPoint(x: c.x + 12 * cos(a), y: c.y + 12 * 0.86 * sin(a))
                    if k == 0 { hex.move(to: p) } else { hex.addLine(to: p) }
                }
                hex.closeSubpath()
                context.fill(hex, with: .color(icon))
            case .stampLocked, .stampDone:
                // A rubber stamp: knob, neck, block, base line.
                let s: CGFloat = 0.86
                context.fill(Path(ellipseIn: oval(c.x, c.y - 12 * s, 6, 6 * s)), with: .color(icon))
                context.fill(Path(CGRect(x: c.x - 3.5, y: c.y - 8 * s, width: 7, height: 9 * s)), with: .color(icon)) // grid: ok board drawing, in the boards' own units
                context.fill(Path(roundedRect: CGRect(x: c.x - 14, y: c.y, width: 28, height: 9 * s), cornerRadius: 2.5), with: .color(icon)) // grid: ok board drawing, in the boards' own units
                context.fill(Path(roundedRect: CGRect(x: c.x - 16, y: c.y + 11 * s, width: 32, height: 3), cornerRadius: 1.5), with: .color(icon)) // grid: ok board drawing, in the boards' own units
            }
        }
        .frame(width: Self.size, height: Self.size)
    }
}

/// The checkpoint Kkul stands on: pressed down, warm brown, with a ring that fills with the
/// lesson's known points, Kkul on top and a bubble above him.
struct CurrentCheckpointShape: View {
    /// Known points of the lesson, 0…1: how far the honey arc runs around the ring.
    let progress: Double
    let label: String
    /// While Kkul walks over, the checkpoint waits empty and the bubble pops up as he lands (0…1).
    var showsKkul = true
    var bubble: Double = 1

    static let size = CGSize(width: 160, height: 230) // grid: ok board drawing, in the boards' own units
    /// The cylinder's center inside the frame.
    static let center = CGPoint(x: 80, y: 150)

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                let c = Self.center
                context.fill(Path(ellipseIn: oval(c.x + 5, c.y + 14, 52, 40)), with: .color(TrailPalette.shadow.opacity(0.22)))
                context.stroke(Path(ellipseIn: oval(c.x, c.y, 50, 43)), with: .color(TrailPalette.ring), lineWidth: 7) // grid: ok board drawing, in the boards' own units
                if progress > 0 {
                    context.stroke(topStartArc(progress: min(progress, 1), c: c), with: .color(TrailPalette.honeyTop),
                                   style: StrokeStyle(lineWidth: 7, lineCap: .round)) // grid: ok board drawing, in the boards' own units
                }
                context.fill(Path(ellipseIn: oval(c.x, c.y + 3, 34, 29)), with: .color(TrailPalette.pressedSide))
                context.fill(Path(ellipseIn: oval(c.x, c.y, 34, 29)), with: .color(TrailPalette.pressedTop))
                var hollow = context
                hollow.clip(to: Path(ellipseIn: oval(c.x, c.y, 34, 29)))
                hollow.fill(Path(ellipseIn: oval(c.x + 3, c.y + 4, 25, 20)), with: .color(TrailPalette.pressedHollow.opacity(0.35)))
            }
            .frame(width: Self.size.width, height: Self.size.height)
            if showsKkul {
                TrailKkul()
                    .frame(width: TrailKkul.size, height: TrailKkul.size)
                    .padding(.leading, Self.center.x - TrailKkul.size / 2) // grid: ok board geometry, Kkul stands on the cylinder
                    .padding(.top, Self.center.y + TrailKkul.standing.y - TrailKkul.size / 2) // grid: ok board geometry
            }
            if bubble > 0 {
                StartBubble(label: label)
                    .frame(width: Self.size.width)
                    .padding(.top, Self.center.y - 108) // grid: ok board geometry
                    .scaleEffect(0.6 + 0.4 * bubble, anchor: .bottom)
                    .opacity(bubble)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
    }

    /// The ring's arc from 12 o'clock, clockwise, `progress` of the way round.
    private func topStartArc(progress: Double, c: CGPoint) -> Path {
        var path = Path()
        let steps = max(2, Int(progress * 72))
        for k in 0...steps {
            let a = -Double.pi / 2 + 2 * .pi * progress * Double(k) / Double(steps)
            let p = CGPoint(x: c.x + 50 * cos(a), y: c.y + 43 * sin(a))
            if k == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        return path
    }
}

/// "Start" above Kkul's head, pointing down at him.
private struct StartBubble: View {
    let label: String

    var body: some View {
        VStack(spacing: 0) {
            Text(label)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(TrailPalette.bubbleText)
                .padding(.horizontal, Space.md)
                .frame(minWidth: 84, minHeight: 30) // grid: ok board geometry
                .background(TrailPalette.bubble, in: .rect(cornerRadius: 9)) // grid: ok board geometry
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(TrailPalette.honeyTop, lineWidth: 2)) // grid: ok board geometry
            Triangle().fill(TrailPalette.honeyTop).frame(width: 16, height: 8)
        }
    }

    private struct Triangle: Shape {
        func path(in rect: CGRect) -> Path {
            Path { p in
                p.move(to: CGPoint(x: rect.minX, y: rect.minY))
                p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
                p.closeSubpath()
            }
        }
    }
}

/// Kkul as he hikes: the honey drop on two little feet (README "Trail Kkul"), in a 100-unit square.
struct TrailKkul: View {
    /// His size on the trail, and his center relative to the checkpoint he stands on.
    static let size: CGFloat = 90
    static let standing = CGPoint(x: 0, y: -27)
    /// On a region's stamp, which is taller.
    static let standingOnStamp = CGPoint(x: 0, y: -33)

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 100, y: size.height / 100)
            for (x, y, rx, ry, angle, inner) in [(34.0, 83.4, 8.4, 5.4, -20.0, (33.2, 84.2, 5.8, 2.9)),
                                                 (66.0, 83.8, 9.0, 5.8, 20.0, (65.2, 84.6, 6.2, 3.1))] {
                var foot = context
                foot.translateBy(x: x, y: y)
                foot.rotate(by: .degrees(angle))
                foot.fill(Path(ellipseIn: oval(0, 0, rx, ry)), with: .color(MascotPalette.shade))
                foot.fill(Path(ellipseIn: oval(inner.0 - x, inner.1 - y, inner.2, inner.3)), with: .color(MascotPalette.body))
            }
            let body = Self.body
            context.fill(body, with: .color(MascotPalette.shade))
            var lit = context
            lit.clip(to: body)
            lit.fill(body.applying(CGAffineTransform(translationX: -5, y: -3)), with: .color(MascotPalette.body))
            var shine = Path()
            shine.move(to: CGPoint(x: 38, y: 33))
            shine.addCurve(to: CGPoint(x: 58, y: 29.5), control1: CGPoint(x: 44, y: 26), control2: CGPoint(x: 54, y: 25))
            shine.addCurve(to: CGPoint(x: 40, y: 40), control1: CGPoint(x: 52, y: 29.5), control2: CGPoint(x: 44, y: 33))
            shine.closeSubpath()
            context.fill(shine, with: .color(MascotPalette.shine))
            context.fill(Path(ellipseIn: oval(30.5, 72.5, 3.9, 2.5)), with: .color(MascotPalette.blush))
            context.fill(Path(ellipseIn: oval(64.5, 72.5, 4.8, 2.7)), with: .color(MascotPalette.blush))
            context.fill(Path(ellipseIn: oval(38, 64.5, 3.1, 3.6)), with: .color(Palette.ink))
            context.fill(Path(ellipseIn: oval(57.5, 64.5, 3.4, 3.7)), with: .color(Palette.ink))
            var smile = Path()
            smile.move(to: CGPoint(x: 43.7, y: 73.5))
            smile.addQuadCurve(to: CGPoint(x: 51.3, y: 73.5), control: CGPoint(x: 47.5, y: 76.9))
            context.stroke(smile, with: .color(Palette.ink), style: StrokeStyle(lineWidth: 2.6, lineCap: .round)) // grid: ok board drawing, in the boards' own units
        }
        .accessibilityLabel("Kkul")
    }

    /// The drop: a pointed top, round bottom.
    static let body: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 50, y: 19.8))
        p.addCurve(to: CGPoint(x: 75.42, y: 42.29), control1: CGPoint(x: 55, y: 20.33), control2: CGPoint(x: 67.05, y: 29.92))
        p.addCurve(to: CGPoint(x: 81, y: 55), control1: CGPoint(x: 79.6, y: 48.48), control2: CGPoint(x: 81, y: 49.36))
        p.addArc(center: CGPoint(x: 50, y: 55), radius: 31, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        p.addCurve(to: CGPoint(x: 24.58, y: 42.29), control1: CGPoint(x: 19, y: 49.36), control2: CGPoint(x: 20.4, y: 48.48))
        p.addCurve(to: CGPoint(x: 50, y: 19.8), control1: CGPoint(x: 32.95, y: 29.92), control2: CGPoint(x: 45, y: 20.33))
        p.closeSubpath()
        return p
    }()
}

/// An ellipse's rectangle from its center and radii.
private func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> CGRect {
    CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2)
}
