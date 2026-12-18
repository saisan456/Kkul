import SwiftUI

/// How far something sits above the page: one short scale of warm shadows instead of
/// hand-picked ones.
///   .elevation(.raised)     a button, a segment's thumb
///   .elevation(.floating)   a card over a scene, a popover, a tooltip, the hover lookup
///   .elevation(.overlay)    a panel over the page: the lesson, a tip, a sheet-like card
/// Flat things (cards in a page, rows) have no shadow: `.card()` gives them their edge.
enum Elevation {
    case raised, floating, overlay

    fileprivate var radius: CGFloat {
        switch self {
        case .raised: 1
        case .floating: 6
        case .overlay: 16
        }
    }

    fileprivate var y: CGFloat {
        switch self {
        case .raised: 1
        case .floating: 4
        case .overlay: 12
        }
    }

    /// Shadow strength: stronger in dark mode, where a brown shadow barely shows on cocoa.
    fileprivate func opacity(_ scheme: ColorScheme) -> Double {
        switch (self, scheme) {
        case (.raised, .dark): 0.4
        case (.raised, _): 0.1
        case (.floating, .dark): 0.45
        case (.floating, _): 0.14
        case (.overlay, .dark): 0.55
        case (.overlay, _): 0.22
        }
    }
}

extension View {
    /// A shadow from the `Elevation` scale.
    func elevation(_ level: Elevation) -> some View {
        modifier(ElevationShadow(level: level))
    }

    /// A card on the page: `Surface.card`, a hairline edge, continuous corners, and a
    /// raised shadow (the shadcn card, in honey). Pass `nil` for a card that sits flat.
    func card(radius: CGFloat = Radius.md, elevation: Elevation? = .raised) -> some View {
        modifier(CardSurface(radius: radius, level: elevation))
    }
}

private struct ElevationShadow: ViewModifier {
    let level: Elevation
    @Environment(\.colorScheme) private var scheme
    private let store = ThemeStore.shared

    func body(content: Content) -> some View {
        let _ = store.theme
        content.shadow(color: Surface.shadow.opacity(level.opacity(scheme)), radius: level.radius, y: level.y)
    }
}

private struct CardSurface: ViewModifier {
    let radius: CGFloat
    let level: Elevation?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle.rounded(radius)
        content
            .background(Surface.card, in: shape)
            .overlay(shape.strokeBorder(Surface.hairline, lineWidth: 1))
            .modifier(OptionalElevation(level: level))
    }
}

private struct OptionalElevation: ViewModifier {
    let level: Elevation?

    func body(content: Content) -> some View {
        if let level { content.elevation(level) } else { content }
    }
}
