import AppKit
import ServiceManagement
import SwiftUI

/// Kkul in the background (S-038): with Hover Lookup on, closing the window keeps Kkul running
/// as the honey drop in the menu bar, with no Dock icon. Open Kkul brings both back; ⌘Q quits.
/// Turning lookup off while the window is closed quits too: there's nothing left to do.
@MainActor
enum Background {
    /// Opens at login (System Settings › General › Login Items). Off until someone turns it on.
    static var opensAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                // macOS may want the person to approve it in Login Items.
                if newValue { SMAppService.openSystemSettingsLoginItems() }
            }
        }
    }

    /// True when macOS started Kkul at login: then it starts quietly in the menu bar.
    static var launchedAtLogin: Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        return event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    static var mainWindow: NSWindow? {
        NSApp.windows.first { $0.identifier?.rawValue.hasPrefix("main") == true || ($0.canBecomeMain && !$0.isSheet && $0.title == "Kkul") }
    }

    /// The window closed: stay in the menu bar without a Dock icon, or quit.
    static func mainWindowClosed(_ model: AppModel) {
        model.isMainWindowOpen = false
        guard model.staysInMenuBar else { return }
        NSApp.setActivationPolicy(.accessory)
    }

    /// Open Kkul (the menu bar, a lookup's M): the window and the Dock icon come back.
    static func showMainWindow(_ model: AppModel, open: OpenWindowAction?) {
        NSApp.setActivationPolicy(.regular)
        if let window = mainWindow {
            window.makeKeyAndOrderFront(nil)
        } else {
            open?(id: "main")
        }
        model.isMainWindowOpen = true
        NSApp.activate()
    }

    /// Lookup turned off with the window closed: quit, since nothing runs in the background.
    static func lookupChanged(_ model: AppModel) {
        guard !model.lookup.isEnabled, !model.isMainWindowOpen,
              !NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeKey && !($0 is NSPanel) }) else { return }
        NSApp.terminate(nil)
    }
}
