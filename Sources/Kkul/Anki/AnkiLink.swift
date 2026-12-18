import AppKit
import Foundation
import KkulKit

/// Kkul's connection to Anki: the address, the last known status, and the decks it uses (S-004).
@Observable
final class AnkiLink {
    enum State: Equatable {
        case checking
        case connected(version: Int)
        case ankiNotOpen
        case addOnMissing

        var isConnected: Bool { if case .connected = self { true } else { false } }
    }

    private(set) var state: State = .checking

    /// Snapshots only: show a state without a real Anki.
    func preview(_ state: State) { self.state = state }
    /// The AnkiConnect address. APP_ANKI_URL overrides it for tests.
    var address: String {
        didSet {
            if !Store.isOverridden { UserDefaults.standard.set(address, forKey: "anki.address") }
            Task { await check() }
        }
    }
    /// The deck whose words count as Already in Anki, and the parent of Kkul's level decks.
    var parentDeck: String = UserDefaults.standard.string(forKey: "anki.parentDeck") ?? "Korean" {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(parentDeck, forKey: "anki.parentDeck") } }
    }
    /// The folder deck inside the parent that holds the level decks.
    var folderDeck: String = UserDefaults.standard.string(forKey: "anki.folderDeck") ?? "Kkul" {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(folderDeck, forKey: "anki.folderDeck") } }
    }

    /// The deck for grammar cards, inside the Kkul folder (S-025).
    var grammarDeckName: String = UserDefaults.standard.string(forKey: "anki.grammarDeck") ?? "Grammar" {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(grammarDeckName, forKey: "anki.grammarDeck") } }
    }

    /// Start Anki hidden in the background whenever Kkul starts, so Review is ready without its window.
    var opensInBackgroundAtLaunch: Bool = UserDefaults.standard.bool(forKey: "anki.openInBackgroundAtLaunch") {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(opensInBackgroundAtLaunch, forKey: "anki.openInBackgroundAtLaunch") } }
    }

    /// True while Kkul starts Anki in the background and waits for AnkiConnect.
    private(set) var isOpeningInBackground = false

    /// Word cards go into one deck per level ("1 Beginner"…), or all into Kkul's folder.
    var splitsByLevel: Bool = UserDefaults.standard.object(forKey: "anki.splitByLevel") as? Bool ?? true {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(splitsByLevel, forKey: "anki.splitByLevel") } }
    }

    /// "Korean::Kkul", or just the parent when the folder is empty.
    var kkulDeck: String { Self.join([parentDeck, folderDeck]) }

    /// "Korean::Kkul::Grammar"
    var grammarDeck: String { Self.join([kkulDeck, grammarDeckName]) }

    /// Deck names joined with "::", skipping empty ones.
    nonisolated static func join(_ parts: [String]) -> String {
        parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: "::")
    }

    init() {
        address = ProcessInfo.processInfo.environment["APP_ANKI_URL"]
            ?? UserDefaults.standard.string(forKey: "anki.address")
            ?? AnkiConnect.defaultURL.absoluteString
    }

    var client: AnkiConnect {
        AnkiConnect(url: URL(string: address) ?? AnkiConnect.defaultURL)
    }

    /// "Korean::Kkul::1 Beginner", or "Korean::Kkul" when cards aren't split by level.
    func deck(for level: WordLevel) -> String {
        splitsByLevel ? Self.join([kkulDeck, level.deckName]) : kkulDeck
    }

    @discardableResult
    func check() async -> State {
        if state != .checking, !state.isConnected { state = .checking }
        let status = await client.status()
        switch status {
        case .connected(let version): state = .connected(version: version)
        case .ankiNotOpen: state = .ankiNotOpen
        case .addOnMissing: state = .addOnMissing
        }
        return state
    }

    /// Opens Anki, then checks again once it has had time to start.
    func openAnki() {
        guard let url = Self.ankiURL else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        Task {
            for _ in 0..<10 {
                try? await Task.sleep(for: .seconds(2))
                if await check().isConnected { return }
            }
        }
    }

    /// Starts Anki hidden, without taking focus, and waits until AnkiConnect answers.
    /// If Anki shows its window anyway, it is hidden again. Returns true once connected.
    @discardableResult
    func openAnkiInBackground() async -> Bool {
        guard !isOpeningInBackground else { return false }
        if await check().isConnected { return true }
        guard let url = Self.ankiURL else { return false }
        isOpeningInBackground = true
        defer { isOpeningInBackground = false }
        state = .checking
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.hides = true
        configuration.addsToRecentItems = false
        _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        let connected = await AnkiLaunch.waitUntilReady(isReady: { @MainActor [self] in
            await client.status() != .ankiNotOpen
        }, between: { @MainActor [self] in
            hideAnki()
        })
        // Anki brings itself to the front as its profile opens, even when asked not to,
        // sometimes just after AnkiConnect answers: keep hiding it for a few more seconds.
        hideAnki()
        Task { @MainActor [self] in
            for _ in 0..<AnkiLaunch.settleChecks {
                try? await Task.sleep(for: .seconds(1))
                hideAnki()
            }
        }
        await check()
        return connected && state.isConnected
    }

    /// Hides Anki while Kkul starts it. Anki activates itself on launch, so this hides it even
    /// when it is frontmost; hiding hands the focus back to the app that had it.
    private func hideAnki() {
        for app in Self.runningAnki where !app.isHidden {
            app.hide()
        }
    }

    var isAnkiRunning: Bool { !Self.runningAnki.isEmpty }

    /// Where Anki is installed, under its current or its older bundle identifier.
    static var ankiURL: URL? {
        AnkiLaunch.bundleIDs.lazy.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.first
    }

    private static var runningAnki: [NSRunningApplication] {
        AnkiLaunch.bundleIDs.flatMap { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
    }

    private static var didOpenAtLaunch = false

    /// At start: open Anki in the background if the setting asks for it. Once per launch,
    /// and never in tests or snapshots.
    func openAtLaunchIfWanted() async -> Bool {
        guard !Self.didOpenAtLaunch else { return false }
        Self.didOpenAtLaunch = true
        guard AnkiLaunch.opensAtStart(enabled: opensInBackgroundAtLaunch, isInstalled: isAnkiInstalled,
                                      isRunning: isAnkiRunning, isTestRun: Store.isOverridden) else { return false }
        return await openAnkiInBackground()
    }

    var isAnkiInstalled: Bool {
        Self.ankiURL != nil
    }
}
