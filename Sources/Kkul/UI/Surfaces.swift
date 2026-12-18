import AppKit
import SwiftUI

/// Surfaces: the ground under every page, and the fills that sit on it.
///
/// With the Honey accent, Kkul has its own solid surfaces: a warm honey cream
/// in light mode and Cocoa in dark mode (red-leaning brown, never olive).
/// They are picked by hand, not mixed from the accent, because a yellow film
/// over gray turns green in the dark.
/// With any other accent, the page stays a plain system surface and
/// only cards and hero fields get a faint accent wash.
/// Increase Contrast always gets plain system surfaces.
enum Surface {
    /// The ground under a page.
    static var canvas: Color {
        honey(light: 0xF2E0BE, dark: 0x1F1915) ?? .clear
    }
    /// A card or grouped block that sits on the canvas.
    static var card: Color {
        honey(light: 0xF9EED8, dark: 0x332822) ?? accentWash(light: 0.09, dark: 0.10)
    }
    /// Hover fill on a row or a card.
    static var hover: Color {
        honey(light: 0xEBD6AE, dark: 0x3A2D24) ?? accentWash(light: 0.12, dark: 0.14)
    }
    /// A soft accent field for one hero element: an empty state, a welcome card, a tag.
    static var hero: Color {
        honey(light: 0xF0CF8E, dark: 0x43301C) ?? accentWash(light: 0.16, dark: 0.18)
    }
    /// Thin rule between groups.
    static var hairline: Color {
        honey(light: 0xDCC59D, dark: 0x43362C) ?? Color(nsColor: .separatorColor)
    }

    /// The color of every shadow (`Elevation`): warm brown in light mode, so a lifted card
    /// never casts a gray smudge on the cream; near-black on cocoa.
    static var shadow: Color {
        honey(light: 0x4A2E12, dark: 0x0A0604) ?? .black
    }

    /// A honey highlighter behind words in text (new words after Find Words).
    /// Solid, and deep in dark mode so light text stays readable.
    static var mark: Color {
        honey(light: 0xFFD98A, dark: 0x6B4A14) ?? accentWash(light: 0.28, dark: 0.32)
    }
    /// The border of an empty checkbox.
    static var checkboxBorder: Color {
        honey(light: 0xB59E82, dark: 0x7A6552) ?? Color(nsColor: .tertiaryLabelColor)
    }

    /// The espresso frame around the main window's page: the toolbar and a
    /// thin border. Clear with other accents and with Increase Contrast.
    static var frame: Color {
        honey(light: 0x62493A, dark: 0x3A2D24) ?? .clear
    }
    /// A control's track on the frame, like the page tabs: a step darker.
    static var frameTrack: Color {
        honey(light: 0x4E3B2D, dark: 0x2A211B) ?? hover
    }
    /// A day on the Stats grids, from a light day (1) to a big one (4): honey getting deeper.
    /// Other accents use their own color, stronger with each step.
    static func heat(_ level: Int) -> Color {
        let step = min(max(level, 1), 4) - 1
        let light: [UInt32] = [0xFFE3A6, 0xFFCB6B, 0xF5A014, 0xB86A00]
        let dark: [UInt32] = [0x5A3F14, 0x8A5A10, 0xD98C0E, 0xFFC247]
        // Solid in every mode, Increase Contrast too: the grid is data, not a surface.
        guard isHoney else {
            let accent = ThemeStore.shared.theme.shades.map { NSColor(hex: $0.base) } ?? .controlAccentColor
            return Color(nsColor: accent).opacity([0.3, 0.5, 0.75, 1][step])
        }
        return Color(light: light[step], dark: dark[step])
    }
    /// A day with nothing on the Stats grids.
    static var heatEmpty: Color {
        isHoney ? Color(light: 0xEBD6AE, dark: 0x45362B) : Color(nsColor: .quaternaryLabelColor)
    }

    /// True while the frame shows (Honey, without Increase Contrast).
    static func showsFrame(_ contrast: ColorSchemeContrast) -> Bool {
        isHoney && contrast != .increased
    }

    /// True while the Honey accent is showing (picked, or the brand on a Multicolor Mac).
    static var isHoney: Bool {
        ThemeStore.shared.theme.shades == Theme.honey.shades
    }

    /// A solid Honey surface, or nil when another accent is showing.
    private static func honey(light: UInt32, dark: UInt32) -> Color? {
        guard isHoney else { return nil }
        return Color(nsColor: NSColor(name: nil) { appearance in
            switch appearance.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua,
                                               .accessibilityHighContrastDarkAqua]) {
            case .darkAqua: NSColor(hex: dark)
            case .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua: .clear
            default: NSColor(hex: light)
            }
        })
    }

    /// The accent at a small opacity, for accents other than Honey. Increase
    /// Contrast drops the wash.
    private static func accentWash(light: Double, dark: Double) -> Color {
        let accent = ThemeStore.shared.theme.shades.map { NSColor(hex: $0.base) } ?? .controlAccentColor
        return Color(nsColor: NSColor(name: nil) { appearance in
            switch appearance.bestMatch(from: [.aqua, .darkAqua, .accessibilityHighContrastAqua,
                                               .accessibilityHighContrastDarkAqua]) {
            case .darkAqua: accent.withAlphaComponent(dark)
            case .accessibilityHighContrastAqua, .accessibilityHighContrastDarkAqua: .clear
            default: accent.withAlphaComponent(light)
            }
        })
    }
}

extension View {
    /// The page ground. Put it on each page's root in the detail column.
    /// Lists and forms inside drop their own background so the canvas shows.
    func warmCanvas() -> some View {
        modifier(WarmCanvas())
    }

    /// The main window's ground with Honey: espresso under the toolbar and
    /// around the pages. Each column then sits on it as a cream sheet
    /// (`pageSheet`). With other accents, the plain canvas.
    func espressoFrame() -> some View {
        modifier(EspressoFrame())
    }

    /// One column of the main window as a raised cream sheet on the espresso
    /// frame, inset by `edges`. Without the frame, nothing changes.
    func pageSheet(_ edges: Edge.Set = [.horizontal, .bottom]) -> some View {
        modifier(PageSheet(edges: edges))
    }

    /// Honey card fills for the rows of a grouped Form (Settings, the
    /// inspector). Other accents keep the system's grouped fill.
    func warmFormRows() -> some View {
        modifier(WarmFormRows())
    }

}

private struct WarmCanvas: ViewModifier {
    // Read the store so a new accent in Settings redraws the canvas.
    private var store = ThemeStore.shared

    func body(content: Content) -> some View {
        let _ = store.theme
        content
            .scrollContentBackground(.hidden)
            // The canvas runs up under the toolbar, and the toolbar draws no
            // background of its own. Otherwise a page with no scroll view at
            // the top (Mine) shows the system's white toolbar band, and the
            // band can linger after switching pages.
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .background {
                ZStack {
                    Rectangle().fill(.background)
                    Surface.canvas
                }
                .ignoresSafeArea()
            }
    }
}

private struct EspressoFrame: ViewModifier {
    private var store = ThemeStore.shared
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let _ = store.theme
        if Surface.showsFrame(contrast) {
            content
                .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
                // The toolbar sits on brown, so its items draw light.
                .toolbarColorScheme(.dark, for: .windowToolbar)
                .background { Surface.frame.ignoresSafeArea() }
        } else {
            content.warmCanvas()
        }
    }
}

private struct PageSheet: ViewModifier {
    let edges: Edge.Set
    private let store = ThemeStore.shared

    init(edges: Edge.Set) {
        self.edges = edges
    }
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let _ = store.theme
        if Surface.showsFrame(contrast) {
            let sheet = RoundedRectangle.rounded(Radius.lg)
            content
                .scrollContentBackground(.hidden)
                .background(Surface.canvas)
                .clipShape(sheet)
                .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                .padding(edges, Space.sm)
        } else {
            content
        }
    }
}

private struct WarmFormRows: ViewModifier {
    private var store = ThemeStore.shared
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let _ = store.theme
        if Surface.isHoney, contrast != .increased {
            content.listRowBackground(Surface.card)
        } else {
            content
        }
    }
}
