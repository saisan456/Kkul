import SwiftUI

/// The page switcher in the middle of the toolbar: an icon and a name per
/// tab, the chosen one on a honey pill that glides between them.
/// Buttons, so each tab works with the keyboard and VoiceOver.
struct PageTabs: View {
    @Binding var selection: PageTab
    @Namespace private var pill
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme
    /// The tab chosen before this one, so the pill stretches toward the new tab.
    @State private var previous: PageTab?

    var body: some View {
        HStack(spacing: Space.xs / 2) {
            ForEach(PageTab.allCases) { tab in
                PageTabButton(tab: tab, isSelected: tab == selection, pill: pill, stretchAnchor: stretchAnchor) {
                    // No withAnimation here: it would animate the whole window's page
                    // swap (the old page fading out over the new one, the details panel
                    // sliding in). Only the pill glides, from `.animation` below.
                    selection = tab
                }
            }
        }
        // On the espresso frame, the names and symbols draw light. Set on
        // the buttons only, so the track keeps this mode's brown.
        .environment(\.colorScheme, Surface.showsFrame(contrast) ? .dark : colorScheme)
        .padding(Space.xs / 2)
        .background(Surface.showsFrame(contrast) ? Surface.frameTrack : Surface.hover, in: Capsule())
        // The pill's spring overshoot and its stretch stay inside the track's outline.
        .clipShape(Capsule())
        .overlay {
            if !Surface.showsFrame(contrast) { Capsule().strokeBorder(Surface.hairline, lineWidth: 1) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pages")
        // ⇧⌘M and ⇧⌘G change the tab without a click: glide the same way.
        .animation(Motion.stretch, value: selection)
        .onChange(of: selection) { old, _ in previous = old }
    }

    /// The pill grows from its back edge, so its front reaches the new tab first.
    private var stretchAnchor: UnitPoint {
        guard let previous, let from = PageTab.allCases.firstIndex(of: previous),
              let to = PageTab.allCases.firstIndex(of: selection) else { return .center }
        return to > from ? .leading : .trailing
    }
}

private struct PageTabButton: View {
    let tab: PageTab
    let isSelected: Bool
    let pill: Namespace.ID
    let stretchAnchor: UnitPoint
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Label {
                // Always as wide as the semibold name, so choosing a tab doesn't
                // resize the control (190 to 191 pt), which re-centered it on a half
                // pixel and blurred the track's edge.
                ZStack {
                    Text(tab.title).fontWeight(.semibold).hidden().accessibilityHidden(true)
                    Text(tab.title)
                }
            } icon: {
                // The new tab's icon gives a little hop (owner's pick 4.6 A + C).
                Image(systemName: tab.symbol)
                    .keyframeAnimator(initialValue: Hop(), trigger: Motion.reduceMotion ? false : isSelected) { icon, hop in
                        icon
                            .rotationEffect(.degrees(hop.tilt))
                            .offset(y: hop.lift) // grid: ok animated hop, not layout
                    } keyframes: { _ in
                        KeyframeTrack(\.lift) {
                            LinearKeyframe(0, duration: 0.06)
                            CubicKeyframe(isSelected ? -3 : 0, duration: Motion.Beat.hop * 0.4)
                            SpringKeyframe(0, duration: Motion.Beat.hop * 0.6, spring: Self.settle(Motion.Beat.hop * 0.6))
                            LinearKeyframe(0, duration: Self.land)
                        }
                        KeyframeTrack(\.tilt) {
                            LinearKeyframe(0, duration: 0.06)
                            CubicKeyframe(isSelected ? -8 : 0, duration: Motion.Beat.hop * 0.4)
                            SpringKeyframe(0, duration: Motion.Beat.hop * 0.6, spring: Self.settle(Motion.Beat.hop * 0.6))
                            LinearKeyframe(0, duration: Self.land)
                        }
                    }
            }
                .labelStyle(.titleAndIcon)
                .font(.body.weight(isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(.secondary))
                .padding(.horizontal, Space.md)
                .frame(minHeight: Layout.buttonHeight)
                .background {
                    // Stretchy honey: the pill pulls long toward the new tab, then
                    // settles. On a container that stays while the pill comes and goes.
                    ZStack {
                        if isSelected {
                            Capsule()
                                .fill(Palette.accent)
                                .shadow(color: Palette.accent.opacity(0.35), radius: 3, y: 1)
                                .matchedGeometryEffect(id: "pill", in: pill)
                        } else if hovering {
                            Capsule().fill(.quaternary)
                        }
                    }
                    .keyframeAnimator(initialValue: 1.0, trigger: Motion.reduceMotion ? false : isSelected) { ground, stretch in
                        ground.scaleEffect(x: stretch, y: 1, anchor: stretchAnchor)
                    } keyframes: { _ in
                        KeyframeTrack {
                            CubicKeyframe(1.0, duration: 0.01)
                            CubicKeyframe(isSelected ? 1.35 : 1, duration: Motion.Beat.stretch * 0.45)
                            SpringKeyframe(1, duration: Motion.Beat.stretch * 0.55, spring: Self.settle(Motion.Beat.stretch * 0.55))
                            LinearKeyframe(1, duration: Self.land)
                        }
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.hover, value: hovering)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(tab.help)
    }

    /// A spring that comes to rest within its keyframe. The default spring needs
    /// about half a second, so a short spring keyframe ended mid-flight and the
    /// timeline held that value: the pill stayed stretched (spilling past the track
    /// on Grammar) and the icon stayed lifted. Same bounce as before.
    static func settle(_ duration: TimeInterval) -> Spring {
        Spring(settlingDuration: duration, dampingRatio: 0.7)
    }

    /// Lands exactly on the resting value at the end of a timeline.
    static let land: TimeInterval = 0.01

    struct Hop {
        var lift: CGFloat = 0
        var tilt: Double = 0
    }
}

private extension PageTab {
    var help: String {
        switch self {
        case .mine: "Show Mine (⇧⌘M)"
        case .grammar: "Show Grammar (⇧⌘G)"
        case .review: "Show Review (⇧⌘R)"
        case .stats: "Show Stats (⇧⌘S)"
        }
    }
}
