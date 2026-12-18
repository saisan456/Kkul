import AppKit
import SwiftUI

/// Kkul's selected list row: full honey with dark ink text (owner's pick, 2026-11-21).
/// The system highlight is a darker orange with white text (2.8:1), so lists that use
/// this hide it and draw their own:
///   List(selection: $sel) { Row().honeySelection(isSelected: sel == id) }
///       .honeySelectionEmphasized(listFocused)
/// While the list has focus in the key window the row is honey with ink text, ink
/// checkboxes and ink tinted symbols. Otherwise it is the softer Hero tone with normal
/// text, like the system's gray selection in a background window.
extension View {
    func honeySelection(isSelected: Bool) -> some View {
        modifier(HoneySelectionRow(isSelected: isSelected))
    }

    /// Whether the list holding the rows has keyboard focus.
    func honeySelectionEmphasized(_ focused: Bool) -> some View {
        environment(\.honeySelectionFocused, focused)
    }
}

/// A list row that reads the selection itself, so moving the selection redraws the
/// highlight of the two rows involved instead of rebuilding the whole list:
///   ForEach(items) { item in HoneySelectableRow { sel == item.id } content: { Row(item) }.tag(item.id) }
struct HoneySelectableRow<Content: View>: View {
    let isSelected: () -> Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        content().honeySelection(isSelected: isSelected())
    }
}

extension EnvironmentValues {
    @Entry var honeySelectionFocused = true
    /// True inside a row drawn on the honey fill, for parts with their own colors.
    @Entry var onHoneySelection = false
}

/// Only the selected row reads the list's focus, so focus moving (every tab switch) restyles
/// one row instead of every row in the list.
private struct HoneySelectionRow: ViewModifier {
    let isSelected: Bool

    func body(content: Content) -> some View {
        if isSelected {
            content.modifier(SelectedHoneyRow())
        } else {
            content
                .background(HidesSystemSelection())
                .listRowBackground(Color.clear)
        }
    }
}

private struct SelectedHoneyRow: ViewModifier {
    let isSelected = true
    @Environment(\.honeySelectionFocused) private var focused
    @Environment(\.controlActiveState) private var activeState
    @Environment(\.colorScheme) private var colorScheme

    private var emphasized: Bool { isSelected && focused && activeState == .key }

    func body(content: Content) -> some View {
        content
            .foregroundStyle(emphasized ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(.primary))
            .tint(emphasized ? Palette.onAccent : nil)
            .environment(\.onHoneySelection, emphasized)
            // Honey is a light fill in both modes. In dark mode the list's vibrancy would
            // lighten the ink, so the row's content draws as in light mode.
            .environment(\.colorScheme, emphasized ? .light : colorScheme)
            .background(HidesSystemSelection())
            .listRowBackground(
                RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
                    .fill(emphasized ? Palette.accent : Surface.hero)
                    .padding(.horizontal, Space.sm)
            )
    }
}

/// Turns off the table's own highlight, so only the honey fill shows. Selection,
/// arrow keys and VoiceOver keep working: only the drawing changes.
private struct HidesSystemSelection: NSViewRepresentable {
    func makeNSView(context: Context) -> FinderView { FinderView() }
    func updateNSView(_ nsView: FinderView, context: Context) {}

    final class FinderView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            var view = superview
            while let current = view {
                if let table = current as? NSTableView {
                    if table.selectionHighlightStyle != .none { table.selectionHighlightStyle = .none }
                    return
                }
                view = current.superview
            }
        }
    }
}
