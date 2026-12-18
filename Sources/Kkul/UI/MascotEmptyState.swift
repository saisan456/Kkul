import SwiftUI

/// An empty page: the honey drop in a mood, a friendly line, and the first
/// thing to do (owner's pick "5C", 2026-11-21). Kkul's ContentUnavailableView.
/// Only the buttons take clicks, so it can sit over a text editor.
///
///     MascotEmptyState(mood: .proud, title: "You know every word here!",
///                      message: "All 23 words are already in your Anki deck.") {
///         Button { model.newText() } label: { ShortcutLabel("New Text", keys: "⌘N") }
///             .buttonStyle(.honeyProminent)
///     }
struct MascotEmptyState<Actions: View>: View {
    let mood: HoneyDrop.Mood
    let title: String
    let message: String
    /// Smaller, for a popover.
    var compact = false
    @ViewBuilder var actions: Actions
    @State private var shown = false

    var body: some View {
        VStack(spacing: Space.sm) {
            VStack(spacing: Space.sm) {
                HoneyDrop(mood: mood, breathes: true)
                    .frame(width: compact ? Self.smallDrop : Self.drop, height: compact ? Self.smallDrop : Self.drop)
                    .padding(.bottom, Space.xs)
                Text(title)
                    .font(compact ? .headline : .title3.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(message)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: Layout.emptyStateWidth)
            .allowsHitTesting(false)
            HStack(spacing: Space.sm) { actions }
                .padding(.top, Space.xs)
        }
        .padding(Space.lg)
        // Never force its container wider: narrow columns clip it instead.
        .frame(minWidth: 0, maxWidth: .infinity)
        .clipped()
        .opacity(shown ? 1 : 0)
        .scaleEffect(shown ? 1 : 0.96)
        .offset(y: shown ? 0 : Space.sm) // grid: ok animated arrival, not layout
        .onAppear {
            guard !shown else { return }
            if Snapshot.isRunning || Motion.reduceMotion { shown = true } else { withAnimation(Motion.appear) { shown = true } }
        }
        .accessibilityElement(children: .contain)
    }

    private static var drop: CGFloat { 64 }
    private static var smallDrop: CGFloat { 44 }
}

extension MascotEmptyState where Actions == EmptyView {
    init(mood: HoneyDrop.Mood, title: String, message: String, compact: Bool = false) {
        self.init(mood: mood, title: title, message: message, compact: compact) { EmptyView() }
    }
}

/// A button title with its shortcut after it, a little fainter: "Paste ⌘V".
struct ShortcutLabel: View {
    let title: String
    let keys: String

    init(_ title: String, keys: String) {
        self.title = title
        self.keys = keys
    }

    var body: some View {
        HStack(spacing: Space.xs) {
            Text(title)
            Text(keys).fontWeight(.regular).opacity(0.7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }
}

/// A keyboard hint that isn't a button, like "↑ ↓ to move".
struct KeyHint: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.callout.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, Space.md)
            .frame(minHeight: Layout.buttonHeight)
            .background(Surface.card, in: Capsule())
            .overlay { Capsule().strokeBorder(Surface.hairline, lineWidth: 1) }
    }
}
