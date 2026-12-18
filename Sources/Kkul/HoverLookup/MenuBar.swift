import AppKit
import SwiftUI

/// The honey drop in the menu bar (S-038, owner's picks 2026-11-22: "C · The mascot's face"
/// icon, "C · Header with the drop" menu). One color like every menu bar icon: happy eyes while
/// Hover Lookup is on, sleepy and dimmed while it's off.
enum MenuBarIcon {
    static func image(on: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 18) // grid: ok the menu bar's icon size
        let image = NSImage(size: size, flipped: true) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            // The drop's own box, without the puddle, so it fills the menu bar's height.
            let box = CGRect(x: 19, y: 13, width: 62, height: 74) // grid: ok the drop's box in the icon's 100-unit space
            let scale = min(rect.width / box.width, rect.height / box.height)
            var transform = CGAffineTransform(translationX: rect.midX - box.midX * scale, y: rect.midY - box.midY * scale)
                .scaledBy(x: scale, y: scale)
            let unit = DropPart.viewBox
            func part(_ kind: DropPart.Kind) -> CGPath? {
                DropPart(kind: kind).path(in: unit).cgPath.copy(using: &transform)
            }
            context.setFillColor(NSColor.black.withAlphaComponent(on ? 1 : 0.55).cgColor)
            if let body = part(.body) { context.addPath(body); context.fillPath() }
            // The face cut out of the drop.
            context.setBlendMode(.clear)
            for kind: DropPart.Kind in on ? [.eyesHappy, .mouthOpen] : [.eyesClosed, .smile] {
                if let path = part(kind) { context.addPath(path); context.fillPath() }
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = on ? "Kkul, Hover Lookup on" : "Kkul, Hover Lookup off"
        return image
    }
}

/// What the drop shows when clicked: a header with the drop and the Hover Lookup switch, then
/// Open Kkul, Settings and Quit Kkul. Nothing else.
struct MenuBarPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        let lookup = model.lookup
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.md) {
                HoneyDrop(mood: lookup.isEnabled ? .happy : .sleepy)
                    .frame(width: Space.section, height: Space.section)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Hover Lookup").font(.headline).lineLimit(1).fixedSize()
                    Text(lookup.isEnabled ? "Hold Shift over Korean" : "Off")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize()
                }
                Spacer(minLength: Space.sm)
                Toggle("Hover Lookup", isOn: Binding(get: { lookup.isEnabled }, set: { setLookup($0) }))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .tint(Palette.accent)
                    .help("Turn Hover Lookup on or off (⌥⌘L)")
            }
            .padding(.horizontal, Space.md)
            .padding(.vertical, Space.sm + Space.xs / 2)
            Divider().padding(.vertical, Space.xs)
            MenuRow(title: "Open Kkul") {
                close()
                Background.showMainWindow(model, open: openWindow)
            }
            MenuRow(title: "Settings…", keys: "⌘,") {
                close()
                NSApp.activate()
                openSettings()
            }
            Divider().padding(.vertical, Space.xs)
            MenuRow(title: "Quit Kkul", keys: "⌘Q") { NSApp.terminate(nil) }
        }
        .padding(Space.xs + 1)
        .frame(width: Layout.menuBarWidth)
    }

    private func setLookup(_ on: Bool) {
        model.lookup.isEnabled = on
        if on, !model.lookup.hasAccessibility { model.lookup.askForAccessibility() }
    }

    /// Closes the menu bar panel after a choice.
    private func close() {
        NSApp.windows.first { $0.className.contains("MenuBarExtra") && $0.isVisible }?.orderOut(nil)
    }
}

/// A menu-like row: highlights on hover like a menu item, with its shortcut on the right.
private struct MenuRow: View {
    let title: String
    var keys: String?
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                if let keys { Text(keys).foregroundStyle(hovering ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(.tertiary)) }
            }
            .foregroundStyle(hovering ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(.primary))
            .padding(.horizontal, Space.md)
            .padding(.vertical, Space.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(hovering ? Palette.accent : .clear, in: .rounded(Radius.xs))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
