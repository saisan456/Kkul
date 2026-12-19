import AppKit
import KkulKit
import SwiftData
import SwiftUI

// Kkul
//   Kkul                      the app
//   APP_STORE=<file> Kkul     use another database (tests, experiments)
//   APP_SNAPSHOT=<dir> Kkul   save a PNG of every page and Settings tab in light and dark mode, then quit
//   APP_SEED=1 Kkul           fill an empty /tmp store with sample words (tools/snap.sh)
//   Kkul --selftest           run the self-test on a /tmp store and quit with 0 or 1 (tools/selftest.sh)
//   Kkul --upgrade-check      open an older database in /tmp, upgrading it, and quit with 0 or 1
//   APP_ACCENT=<id> Kkul      run with another accent from Theme.all (UI/Theme.swift)
//   APP_GRID=1 Kkul           draw the 8 pt grid and the layout probes over the window

@main
struct KkulApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel(container: Store.makeContainer())
    @ObservedObject private var menu = MenuState.shared

    var body: some Scene {
        Window("Kkul", id: "main") {
            ContentView()
                .environment(model)
                .themed()
                .overlay { if GridOverlay.enabled { GridOverlay() } }
                .frame(minWidth: Layout.windowMin.width, minHeight: Layout.windowMin.height)
        }
        .modelContainer(model.container)
        .defaultSize(width: 1100, height: 720)
        .windowToolbarStyle(.unified)
        .commands {
            ToolbarCommands()
            CommandGroup(before: .toolbar) {
                Button("Mine") { model.page = .mine }
                    .keyboardShortcut("m", modifiers: [.command, .shift])
                #if PRIVATE_COURSE
                Button("Grammar") { model.tab = .grammar }
                    // ⇧⌘G lives on the private course's item in the Grammar menu; this one returns to the last list.
                #else
                Button("Grammar") { model.tab = .grammar }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
                #endif
                Button("Review") { model.page = .review }
                    .keyboardShortcut("r", modifiers: [.command, .shift])
                Button("Stats") { model.page = .stats }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                Divider()
                Button("Recent Texts") {
                    // The popover hangs from the clock on the Mine page.
                    model.page = .mine
                    model.showsRecentSessions = true
                }
                    .keyboardShortcut("y", modifiers: [.command, .shift])
                Button("All Texts…") {
                    model.page = .mine
                    model.showsAllSessions = true
                }
                    .keyboardShortcut("y")
                Divider()
            }
            CommandGroup(replacing: .newItem) {
                Button("New Text") {
                    model.page = .mine
                    model.newText()
                }
                .keyboardShortcut("n")
                Button("Open Subtitles or Picture…") { model.chooseFile() }
                    .keyboardShortcut("o")
                Button("Import Dictionary…") { model.library.chooseAndImport() }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                Button("Download Dictionaries…") { model.showDownloads() }
                    .keyboardShortcut("d", modifiers: [.command, .shift])
            }
            CommandMenu("Words") {
                Button("Find Words") { model.findWords() }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!menu.canFindWords)
                Button("Edit Text") { model.editText() }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(!menu.hasSession)
                Button("Add to Anki") { model.addToAnki() }
                    .keyboardShortcut(.return, modifiers: [.command, .shift])
                    .disabled(!menu.hasSession)
                Button("Remove from Anki…") {
                    // The question shows on the Mine page, under the word list.
                    guard model.removeBlocker == nil else { return }
                    model.page = .mine
                    model.confirmsRemovingWords = true
                }
                    .keyboardShortcut(.delete, modifiers: [.command, .shift])
                    .disabled(!menu.hasSession)
                Button("Check Anki Again") { model.retryAnki() }
                    .keyboardShortcut("r")
                Divider()
                Button("Mark as Known") { if let word = model.selectedWord { model.toggleKnown(word) } }
                    .keyboardShortcut("k")
                    .disabled(!menu.hasSession)
                Button("Ignore") { if let word = model.selectedWord { model.toggleIgnored(word) } }
                    .keyboardShortcut("j")
                    .disabled(!menu.hasSession)
                Button(menu.showsWholeText ? "Hide Full Text" : "Show Full Text") { model.showsWholeText.toggle() }
                    .keyboardShortcut("t", modifiers: [.command, .option])
                    .disabled(!menu.hasSession)
                Divider()
                Button(menu.showsInspector ? "Hide Details" : "Show Details") { model.showsInspector.toggle() }
                    .keyboardShortcut("i", modifiers: [.command, .option])
                Button(menu.lookupEnabled ? "Turn Off Hover Lookup" : "Turn On Hover Lookup") {
                    model.lookup.isEnabled.toggle()
                    menu.lookupEnabled = model.lookup.isEnabled
                    if model.lookup.isEnabled, !model.lookup.hasAccessibility {
                        model.settingsTab = .lookup
                        model.lookup.askForAccessibility()
                    }
                }
                    .keyboardShortcut("l", modifiers: [.command, .option])
            }
            CommandMenu("Review") {
                Button("Study Kkul Words") {
                    model.page = .review
                    Task { await model.review.start() }
                }
                    .keyboardShortcut("r", modifiers: [.command, .option])
                Divider()
                Button("Show Answer") { model.review.reveal() }
                    .keyboardShortcut(.space, modifiers: [])
                    .disabled(!menu.reviewCard || menu.reviewAnswer)
                ForEach(AnkiReview.Rating.allCases, id: \.self) { rating in
                    Button(rating.title) { Task { await model.review.answer(rating) } }
                        .keyboardShortcut(KeyEquivalent(Character("\(rating.key)")), modifiers: [])
                        .disabled(!menu.reviewAnswer)
                }
                Button("Replay Audio") { model.review.replay() }
                    .keyboardShortcut("r", modifiers: [])
                    .disabled(!menu.reviewAnswer)
                Divider()
                Button("Open Anki in Background") { Task { await model.openAnkiInBackground() } }
                    .keyboardShortcut("a", modifiers: [.command, .option])
                Button("Sync with AnkiWeb") { Task { await model.review.sync() } }
                    .keyboardShortcut("y", modifiers: [.command, .option])
                    .disabled(menu.syncing)
                Divider()
                Button("Back to Decks") { model.review.stop() }
                    .keyboardShortcut(.escape, modifiers: [])
                    .disabled(!menu.reviewing)
            }
            CommandMenu("Grammar") {
                #if PRIVATE_COURSE
                if menu.showsCourse {
                    Button(CourseNames.pageTitle) { model.page = .grammar }
                        .keyboardShortcut("g", modifiers: [.command, .shift])
                }
                #endif
                Button("Official Grammar (NIKL)") { model.page = .grammarOfficial }
                    .keyboardShortcut("g", modifiers: [.command, .option, .shift])
                Divider()
                Button("Show Current Checkpoint") { model.showCurrentCheckpoint() }
                    .keyboardShortcut("j", modifiers: [.command, .shift])
                    .disabled(!menu.onGrammarTrail)
                Button("Back to Trail") { model.closeCheckpoint() }
                    .keyboardShortcut("[")
                    .disabled(!menu.onLessonPage)
                Divider()
                Button("Mark as New") { model.setSelectedGrammarStatus(.new) }
                    .keyboardShortcut("1")
                    .disabled(!menu.hasGrammarPoint)
                Button("Mark as Learning") { model.setSelectedGrammarStatus(.learning) }
                    .keyboardShortcut("2")
                    .disabled(!menu.hasGrammarPoint)
                Button("Mark as Known") { model.setSelectedGrammarStatus(.known) }
                    .keyboardShortcut("3")
                    .disabled(!menu.hasGrammarPoint)
                Divider()
                Button("Add Grammar to Anki") { model.addSelectedGrammarToAnki() }
                    .keyboardShortcut(.return, modifiers: [.command, .option])
                    .disabled(!menu.hasGrammarPoint)
                Button("Remove Grammar from Anki…") { model.removeSelectedGrammarFromAnki() }
                    .keyboardShortcut(.delete, modifiers: [.command, .option])
                    .disabled(!menu.hasGrammarPoint)
            }
        }

        .commands {
            CommandGroup(replacing: .help) {
                Button("Kkul Tour") { model.startTour() }
                Button("What's New in Kkul") { model.showsWhatsNew = true }
                    .disabled(menu.showsTour)
                Divider()
                Button("Send Feedback…") {
                    NSWorkspace.shared.open(URL(string: "https://github.com/saisan456/Kkul/issues/new")!)
                }
            }
        }

        // The honey drop in the menu bar (S-038).
        MenuBarExtra {
            MenuBarPanel()
                .environment(model)
                .themed()
        } label: {
            Image(nsImage: MenuBarIcon.image(on: menu.lookupEnabled))
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(model)
                .themed()
        }
        .windowResizability(.contentSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Started from a terminal, the process is not a foreground app yet.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        // Started at login with lookup on: start quietly in the menu bar.
        if Background.launchedAtLogin {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                if ServiceProvider.shared.model?.staysInMenuBar == true { Background.mainWindow?.close() }
            }
        }
        // Services > Mine in Kkul (S-017).
        NSApp.servicesProvider = ServiceProvider.shared
        NSUpdateDynamicServices()
    }

    /// With Hover Lookup on, closing the window keeps Kkul in the menu bar (S-038).
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !(ServiceProvider.shared.model?.staysInMenuBar ?? false)
    }


    /// The self-test's result becomes the exit code, after a normal quit.
    func applicationWillTerminate(_ notification: Notification) {
        if SelfTest.requested { exit(SelfTest.exitCode) }
    }
}

/// Where the data lives: ~/Library/Application Support/Kkul/Kkul.store
enum Store {
    /// True when APP_STORE points somewhere else (tests, snapshots, seed data).
    static var isOverridden: Bool {
        !(ProcessInfo.processInfo.environment["APP_STORE"] ?? "").isEmpty
    }

    static var url: URL {
        if let path = ProcessInfo.processInfo.environment["APP_STORE"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        let dir = URL.applicationSupportDirectory.appending(path: "Kkul", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "Kkul.store")
    }

    /// The imported dictionaries, in SQLite next to the SwiftData store.
    static var dictionaryURL: URL {
        if isOverridden { return URL(fileURLWithPath: url.path + "-dictionaries.sqlite") }
        return url.deletingLastPathComponent().appending(path: "Dictionaries.sqlite")
    }

    /// Card pictures downloaded from Pixabay, one file per word (PictureStore).
    static var picturesURL: URL {
        if isOverridden { return URL(fileURLWithPath: url.path + "-pictures", isDirectory: true) }
        return url.deletingLastPathComponent().appending(path: "Pictures", directoryHint: .isDirectory)
    }

    static func makeContainer() -> ModelContainer {
        let container: ModelContainer
        do {
            container = try ModelContainer(for: MiningSession.self, Word.self, SkippedWord.self, GrammarMark.self, StudyEvent.self, WordMark.self, configurations: ModelConfiguration(url: url))
        } catch {
            if upgradeCheck { print("UPGRADE FAIL \(url.lastPathComponent): \(error)") }
            fatalError("Could not open the database at \(url.path): \(error)")
        }
        if upgradeCheck { finishUpgradeCheck(container) }
        return container
    }

    /// `--upgrade-check` (tools/selftest.sh): open an older version's database copied to /tmp,
    /// which upgrades it the way a real launch would, print what's in it, and quit. A failed
    /// upgrade would crash every launch for people updating Kkul.
    private static var upgradeCheck: Bool { CommandLine.arguments.contains("--upgrade-check") && isOverridden }

    private static func finishUpgradeCheck(_ container: ModelContainer) {
        let context = ModelContext(container)
        let texts = (try? context.fetchCount(FetchDescriptor<MiningSession>())) ?? -1
        let words = (try? context.fetchCount(FetchDescriptor<Word>())) ?? -1
        let events = (try? context.fetchCount(FetchDescriptor<StudyEvent>())) ?? -1
        let ok = texts > 0 && words > 0
        print("UPGRADE \(ok ? "PASS" : "FAIL") \(url.lastPathComponent): \(texts) texts, \(words) words, \(events) study entries")
        exit(ok ? 0 : 1)
    }
}

/// Services > Mine in Kkul: selected text in any app becomes a session (S-017).
final class ServiceProvider: NSObject {
    static let shared = ServiceProvider()
    /// Set by ContentView once the window's model exists.
    var model: AppModel?

    @objc func mineText(_ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        guard let text = pasteboard.string(forType: .string), let model else {
            error.pointee = "Kkul couldn't read the selected text." as NSString
            return
        }
        NSApp.activate()
        model.mine(text)
    }
}
