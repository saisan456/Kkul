import AppKit
import SwiftUI

/// Settings > Lookup: Shift-hover lookup on or off, reading pictures of text, and the two
/// permissions it needs, each with a button to grant it.
struct LookupSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let lookup = model.lookup
        @Bindable var bindable = lookup
        @Bindable var app = model
        Section {
            Toggle("Look up words when holding Shift", isOn: $bindable.isEnabled)
            Toggle("Read video subtitles and pictures of text", isOn: $bindable.readsScreen)
                .disabled(!lookup.isEnabled)
        } footer: {
            Text("Hold Shift on its own and point at Korean in any app. Typing with Shift (ㅆ, ㄲ, capitals) never shows the popup. While it shows: A adds the word to Anki, P plays it, K marks it Known, I ignores it, ← → shows other matches, M mines the line, Esc closes.")
        }
        Section {
            Toggle("Keep Kkul in the menu bar when the window closes", isOn: $app.keepsInMenuBar)
            Toggle("Open at login", isOn: Binding(get: { Background.opensAtLogin }, set: { Background.opensAtLogin = $0 }))
        } header: {
            Text("Background")
        } footer: {
            Text(lookup.isEnabled
                 ? "Closing the window keeps lookup working: Kkul leaves the Dock and waits in the menu bar. ⌘Q quits."
                 : "Turn on Hover Lookup first: without it, Kkul has nothing to do in the background.")
        }
        .disabled(!lookup.isEnabled)
        Section("Permissions") {
            permission("Accessibility", granted: lookup.hasAccessibility,
                       detail: "Lets Kkul notice the Shift key and read the word under your pointer in other apps, only while you hold Shift. Nothing leaves your Mac.",
                       grant: lookup.askForAccessibility,
                       pane: "Privacy_Accessibility")
            permission("Screen Recording", granted: lookup.hasScreenRecording,
                       detail: "Only for subtitles and pictures: reads a small strip around the pointer, on this Mac, while you hold Shift. Never records or saves your screen.",
                       grant: lookup.askForScreenRecording,
                       pane: "Privacy_ScreenCapture")
        }
        .onAppear { lookup.refreshPermissions() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            lookup.refreshPermissions()
            if lookup.isEnabled { lookup.start() }
        }
    }

    private func permission(_ name: String, granted: Bool, detail: String, grant: @escaping () -> Void, pane: String) -> some View {
        HStack(spacing: Space.md) {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle")
                .foregroundStyle(granted ? AnyShapeStyle(.green) : AnyShapeStyle(.orange))
                .font(.title3)
            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            if granted {
                Text("Allowed").foregroundStyle(.secondary)
            } else {
                Button("Allow…") {
                    grant()
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
                }
                .help("Open System Settings to allow \(name) for Kkul")
            }
        }
    }
}
