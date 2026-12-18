import AppKit
import IOKit.pwr_mgt
import KkulKit
import SwiftData
import SwiftUI

/// Screenshot mode for agents.
///   APP_STORE=/tmp/test.store APP_SNAPSHOT=/tmp/shots ~/Applications/Kkul.app/Contents/MacOS/Kkul
/// writes <page>-light.png and <page>-dark.png for every sidebar page, and
/// settings-<tab>-light.png and settings-<tab>-dark.png for every Settings tab, then quits.
/// Each PNG gets a <page>-<mode>-layout.json with the grid probes (tools/check-layout.swift).
/// APP_SNAPSHOT_PAGES=mine,dictionaries limits the pages. Add "settings" to include Settings.
/// Add APP_ACCENT=<id> to see the pages in another accent.
enum Snapshot {
    static var isRunning: Bool { !(ProcessInfo.processInfo.environment["APP_SNAPSHOT"] ?? "").isEmpty }

    static func runIfRequested(model: AppModel, openSettings: OpenSettingsAction) {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["APP_SNAPSHOT"], !dir.isEmpty else { return }
        // Snapshots never run against the real database.
        guard Store.isOverridden else {
            print("SNAPSHOT refused: set APP_STORE to a file in /tmp")
            NSApp.terminate(nil)
            return
        }
        let only = env["APP_SNAPSHOT_PAGES"].map { Set($0.split(separator: ",").map(String.init)) }
        Task {
            // A sleeping display gives screencapture nothing. Declaring user
            // activity wakes it; the assertion keeps it on until the run quits.
            var activity: IOPMAssertionID = 0
            IOPMAssertionDeclareUserActivity("Snapshots" as CFString, kIOPMUserActiveLocal, &activity)
            var awake: IOPMAssertionID = 0
            IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                        IOPMAssertionLevel(kIOPMAssertionLevelOn), "Snapshots" as CFString, &awake)
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? await Task.sleep(for: .seconds(1.5))
            for mode in ["light", "dark"] {
                NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                for page in Page.allCases where only?.contains(page.rawValue) ?? true {
                    model.page = page
                    try? await Task.sleep(for: .seconds(0.8))
                    capture(to: "\(dir)/\(page.rawValue)-\(mode).png")
                }
                // States a page shows only during work (an import in progress).
                for state in states where only?.contains(state.name) ?? true {
                    model.page = state.page
                    state.enter(model)
                    try? await Task.sleep(for: .seconds(0.8))
                    capture(to: "\(dir)/\(state.name)-\(mode).png")
                    state.leave(model)
                }
            }
            if only == nil || only?.contains("settings") == true {
                let main = NSApp.windows.first { $0.canBecomeMain && !$0.isSheet }
                openSettings()
                try? await Task.sleep(for: .seconds(1))
                for mode in ["light", "dark"] {
                    NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                    for tab in SettingsTab.allCases {
                        model.settingsTab = tab
                        try? await Task.sleep(for: .seconds(0.8))
                        let settings = NSApp.windows.first { $0.isVisible && $0 !== main && !$0.isSheet && $0.styleMask.contains(.titled) }
                        capture(to: "\(dir)/settings-\(tab.rawValue)-\(mode).png", window: settings)
                        if tab == .dictionaries {
                            showImports(model)
                            try? await Task.sleep(for: .seconds(0.8))
                            capture(to: "\(dir)/settings-dictionaries-importing-\(mode).png", window: settings)
                            model.library.jobs = []
                        }
                    }
                }
            }
            // The menu bar drop, large, on light and dark (it's a template image).
            for on in [true, false] {
                let icon = MenuBarIcon.image(on: on)
                let size = NSSize(width: 72, height: 72)
                let image = NSImage(size: NSSize(width: size.width * 2, height: size.height), flipped: false) { rect in
                    for (index, background, ink) in [(0, NSColor.white, NSColor.black), (1, NSColor(white: 0.15, alpha: 1), NSColor.white)] {
                        let half = NSRect(x: CGFloat(index) * size.width, y: 0, width: size.width, height: size.height)
                        background.setFill(); half.fill()
                        let tinted = NSImage(size: icon.size, flipped: false) { r in
                            icon.draw(in: r); ink.set(); r.fill(using: .sourceAtop); return true
                        }
                        tinted.draw(in: half.insetBy(dx: 12, dy: 12))
                    }
                    return true
                }
                if let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: "\(dir)/menubar-icon-\(on ? "on" : "off").png"))
                }
            }
            print("SNAPSHOT done \(dir)")
            // An open sheet refuses terminate, and the run would wait forever.
            for window in NSApp.windows { if let sheet = window.attachedSheet { window.endSheet(sheet) } }
            NSApp.terminate(nil)
        }
    }

    /// The marks the stamp snapshot turns Known, to turn back after.
    @MainActor private static var stampMarks: [String] = []

    /// The trail the grammar-* states show: the private course's when the build has it, else the official one.
    #if PRIVATE_COURSE
    private static let course = GrammarSource.course, coursePage = Page.grammar, coursePoint = "can-cant"
    private static func spot(_ region: Int) -> String { ["course-10", "course-35", "course-48", "course-64", "course-80", "course-95"][region] }
    private static var lockedSpot: String { "course-14" }
    #else
    private static let course = GrammarSource.nikl, coursePage = Page.grammarOfficial, coursePoint = "nikl-42"
    private static func spot(_ region: Int) -> String {
        let checkpoints = AppModel.trail(course).sections[region].checkpoints
        return checkpoints[checkpoints.count / 2].id
    }
    private static var lockedSpot: String { AppModel.trail(course).checkpoints[4].id }
    #endif

    typealias State = (name: String, page: Page, enter: (AppModel) -> Void, leave: (AppModel) -> Void)

    /// Extra snapshot pages: a name, the sidebar page, and how to enter and leave the state.
    private static let states: [State] = pageStates + courseStates

    #if PRIVATE_COURSE
    private static let courseStates: [State] = [
        ("tour-grammar", .mine, { model in
            showTour(model, .grammar)
            model.tour.grammarChoice = .both
            model.tour.courseLesson = 29
        }, { model in model.showsTour = false }),
    ]
    #else
    private static let courseStates: [State] = []
    #endif

    private static let pageStates: [State] = [
        // The trail: a lesson page, a checkpoint's card, and further down the trail.
        ("grammar-detail", coursePage, { model in model.showGrammar(coursePoint) }, { model in model.openCheckpoints[course] = nil }),
        ("grammar-card", coursePage, { model in
            model.trailPopovers[course] = AppModel.trail(course).current(known: model.knownGrammar())?.id
        }, { model in model.trailPopovers[course] = nil }),
        ("grammar-locked", coursePage, { model in model.revealCheckpoint(lockedSpot, source: course) },
         { model in model.trailPopovers[course] = nil }),
        // The top of the trail: the course switch in Seoul's corner.
        ("grammar-top", coursePage, { model in model.trailScrollRequests[course] = "top" }, { model in model.showCurrentCheckpoint() }),
        ("grammar-seoul", coursePage, { model in model.trailScrollRequests[course] = spot(0) }, { model in model.showCurrentCheckpoint() }),
        ("grammar-bukhansan", coursePage, { model in model.trailScrollRequests[course] = spot(1) }, { model in model.showCurrentCheckpoint() }),
        ("grammar-jeonju", coursePage, { model in model.trailScrollRequests[course] = spot(2) }, { model in model.showCurrentCheckpoint() }),
        ("grammar-gyeongju", coursePage, { model in model.trailScrollRequests[course] = spot(3) }, { model in model.showCurrentCheckpoint() }),
        ("grammar-busan", coursePage, { model in model.trailScrollRequests[course] = spot(4) }, { model in model.showCurrentCheckpoint() }),
        ("grammar-jeju", coursePage, { model in model.trailScrollRequests[course] = spot(5) }, { model in model.showCurrentCheckpoint() }),
        // Kkul halfway through walking on to the next checkpoint.
        ("grammar-walk", coursePage, { model in
            let trail = AppModel.trail(course)
            guard let current = trail.current(known: model.knownGrammar()), current.index > 0 else { return }
            model.trailKkulAt[course] = trail.checkpoints[current.index - 1].id
            model.noteKkul(at: current.id, source: course)
            model.trailWalkFreeze = (model.trailWalks[course]?.first?.duration ?? 0) * 0.45
            model.trailScrollRequests[course] = current.id
        }, { model in
            model.trailWalkFreeze = nil
            model.trailWalks[course] = nil
        }),
        // The thump: Kkul just landed on Seoul's stamp, which turns honey with a ring rippling out.
        ("grammar-stamp", coursePage, { model in
            let seoul = AppModel.trail(course).sections[0].checkpoints
            stampMarks = seoul.flatMap(\.markIDs).filter { !model.knownGrammar().contains($0) }
            model.trailKkulAt[course] = seoul[seoul.count - 1].id
            model.setGrammarStatus(.known, for: stampMarks)
            model.noteKkul(at: AppModel.trail(course).current(known: model.knownGrammar())?.id, source: course)
            model.trailWalkFreeze = (model.trailWalks[course]?.first?.lands ?? 0) + Motion.Beat.walkLand * 0.4
            model.trailScrollRequests[course] = seoul[seoul.count - 1].id
        }, { model in
            model.trailWalkFreeze = nil
            model.trailWalks[course] = nil
            model.setGrammarStatus(.new, for: stampMarks)
        }),
        // Then hopping into Bukhansan from the top of its trail.
        ("grammar-enter", coursePage, { model in
            let trail = AppModel.trail(course)
            let seoul = trail.sections[0].checkpoints
            stampMarks = seoul.flatMap(\.markIDs).filter { !model.knownGrammar().contains($0) }
            model.trailKkulAt[course] = seoul[seoul.count - 1].id
            model.setGrammarStatus(.known, for: stampMarks)
            model.noteKkul(at: trail.current(known: model.knownGrammar())?.id, source: course)
            if let enter = model.trailWalks[course]?.last { model.trailWalkFreeze = enter.delay + enter.lands * 0.6 }
            model.trailScrollRequests[course] = trail.sections[1].checkpoints[0].id
        }, { model in
            model.trailWalkFreeze = nil
            model.trailWalks[course] = nil
            model.setGrammarStatus(.new, for: stampMarks)
        }),
        ("grammar-nomatch", coursePage, { model in model.grammarSearches[course] = "ㅂ니다요" }, { model in model.grammarSearches[course] = "" }),
        ("mine-anki-closed", .mine, { model in model.anki.preview(.ankiNotOpen) }, { model in Task { await model.anki.check() } }),
        ("grammar-search", coursePage, { model in model.grammarSearches[course] = "because" }, { model in model.grammarSearches[course] = "" }),
        ("official-detail", .grammarOfficial, { model in model.showGrammar("nikl-113") }, { model in model.openCheckpoints[.nikl] = nil }),
        ("official-shared", .grammarOfficial, { model in model.showGrammar("nikl-42") }, { model in model.openCheckpoints[.nikl] = nil }),
        // S-040: a narrow window folds the text to the top; Full Text opens it over the list.
        ("mine-narrow", .mine, { model in
            resizeMain(to: Layout.windowMin)
            model.selection = model.currentSession?.sortedWords.first { $0.korean == "편의점" }?.uid
        }, { model in
            model.selection = nil
            resizeMain(to: nil)
        }),
        ("mine-full-text", .mine, { model in
            resizeMain(to: Layout.windowMin)
            model.selection = model.currentSession?.sortedWords.first { $0.korean == "편의점" }?.uid
            model.showsWholeText = true
        }, { model in
            model.showsWholeText = false
            model.selection = nil
            resizeMain(to: nil)
        }),
        ("mine-selected", .mine, { model in
            model.selection = model.currentSession?.sortedWords.first { $0.korean == "그리움" }?.uid
            model.showsInspector = true
        }, { model in
            model.showsInspector = false
            model.selection = nil
        }),
        ("mine-empty", .mine, { model in
            model.currentSessionID = nil
        }, { model in model.currentSessionID = (try? model.container.mainContext.fetch(FetchDescriptor<MiningSession>()))?.first?.uid }),
        ("mine-first-run", .mine, { model in
            model.currentSessionID = nil
            model.previewFirstRun = true
        }, { model in
            model.previewFirstRun = false
            model.currentSessionID = (try? model.container.mainContext.fetch(FetchDescriptor<MiningSession>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])))?.first?.uid
        }),
        ("mine-picture", .mine, { model in
            let size = NSSize(width: 640, height: 360)
            let image = NSImage(size: size)
            image.lockFocus()
            NSColor(calibratedRed: 0.15, green: 0.2, blue: 0.3, alpha: 1).setFill()
            NSRect(origin: .zero, size: size).fill()
            ("너를 처음 만났던 그 날" as NSString).draw(at: NSPoint(x: 120, y: 60), withAttributes:
                [.font: NSFont.boldSystemFont(ofSize: 40), .foregroundColor: NSColor.white])
            image.unlockFocus()
            model.currentSessionID = nil
            model.sourcePicture = image
            model.draft = "너를 처음 만났던 그 날"
        }, { model in
            model.sourcePicture = nil
            model.draft = ""
            model.currentSessionID = (try? model.container.mainContext.fetch(FetchDescriptor<MiningSession>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])))?.first?.uid
        }),
        ("mine-not-checked", .mine, { model in
            for word in model.currentSession?.words ?? [] where word.wordStatus == .new { word.wordStatus = .notChecked }
        }, { model in
            for word in model.currentSession?.words ?? [] where word.wordStatus == .notChecked { word.wordStatus = .new }
        }),
        ("mine-adding", .mine, { model in
            model.isAdding = true
            model.addProgress = (4, 7)
            for word in model.currentSession?.sortedWords.prefix(4) ?? [] { word.wordStatus = .added }
        }, { model in
            model.isAdding = false
            for word in model.currentSession?.words ?? [] where word.wordStatus == .added { word.wordStatus = .new }
        }),
        ("mine-added", .mine, { model in
            let words = model.currentSession?.sortedWords.filter { $0.isTicked && $0.wordStatus == .new } ?? []
            for word in words { word.wordStatus = .added }
            words.last?.wordStatus = .failed
            words.last?.errorMessage = "Cannot create note because it is a duplicate"
            model.addSummary = "Added \(words.count - 1) words. 1 couldn't be added."
        }, { model in
            model.addSummary = nil
            for word in model.currentSession?.words ?? [] where [.added, .failed].contains(word.wordStatus) { word.wordStatus = .new }
        }),
        // After Add to Anki: the button turns into Remove from Anki.
        ("mine-remove", .mine, { model in
            let words = model.currentSession?.sortedWords ?? []
            for (i, word) in words.enumerated() where word.isTicked && word.wordStatus == .new {
                word.wordStatus = .added
                word.ankiNoteID = 9000 + i
            }
            model.addSummary = "Added 7 words to Korean::Kkul."
        }, { model in
            model.addSummary = nil
            for word in model.currentSession?.words ?? [] where word.ankiNoteID >= 9000 {
                word.wordStatus = .new
                word.ankiNoteID = 0
            }
        }),
        ("grammar-remove", coursePage, { model in
            model.grammarSelections[course] = coursePoint
            if let point = AppModel.grammarPoint(coursePoint) { model.mark(for: point).ankiNoteID = 9999 }
        }, { model in
            if let point = AppModel.grammarPoint(coursePoint) { model.mark(for: point).ankiNoteID = 0 }
            model.grammarSelections[course] = GrammarCatalog.of(course).points.first?.id
        }),
        ("mine-editing", .mine, { model in
            let word = model.currentSession?.sortedWords.first { $0.korean == "쐬다" }
            model.selection = word?.uid
            model.editingWordID = word?.uid
        }, { model in
            model.editingWordID = nil
            model.selection = nil
        }),
        // The inspector with nothing selected, over the editor.
        ("mine-inspector-empty", .mine, { model in
            model.currentSessionID = nil
            model.selection = nil
            model.showsInspector = true
        }, { model in
            model.showsInspector = false
            model.currentSessionID = (try? model.container.mainContext.fetch(FetchDescriptor<MiningSession>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])))?.first?.uid
        }),
        ("mine-inspector", .mine, { model in
            model.selection = model.currentSession?.sortedWords.first { $0.korean == "쐬다" }?.uid
            model.showsInspector = true
        }, { model in
            model.showsInspector = false
            model.selection = nil
        }),
        // The smallest window: nothing may be cut off at either edge.
        ("grammar-narrow", coursePage, { _ in resizeMain(to: Layout.windowMin) }, { _ in resizeMain(to: nil) }),
        ("official-narrow", .grammarOfficial, { _ in resizeMain(to: Layout.windowMin) }, { _ in resizeMain(to: nil) }),
        ("mine-inspector-narrow", .mine, { model in
            resizeMain(to: Layout.windowMin)
            model.selection = model.currentSession?.sortedWords.first { $0.korean == "쐬다" }?.uid
            model.showsInspector = true
        }, { model in
            model.showsInspector = false
            model.selection = nil
            resizeMain(to: nil)
        }),
        // Stats (S-028–S-032): the other grids, the cards below the fold, the narrow window, no history.
        // S-041: studying, from the fake Anki's sample cards (tools/fake-anki.py --review-sample).
        ("review-question", .review, { model in Task { await model.review.start() } }, { model in model.review.stop() }),
        ("review-answer", .review, { model in Task { @MainActor in await model.review.start(); model.review.reveal() } },
         { model in model.review.stop() }),
        ("review-problem", .review, { model in
            Task { @MainActor in await model.review.previewProblem(ReviewModel.explain("Use reviewer.answer for the active GUI card.")) }
        }, { model in model.review.stop() }),
        ("review-pressed", .review, { model in Task { await model.review.previewPressed(.good) } },
         { model in model.review.endPreviewPressed(); model.review.stop() }),
        ("review-done", .review, { model in Task { await model.review.start(deck: "Korean::Kkul::Grammar") } },
         { model in model.review.stop() }),
        ("review-no-anki", .review, { model in model.review.preview(.ankiNotOpen) }, { model in model.review.endPreview() }),
        ("review-collapsed", .review, { model in model.review.collapseAll() }, { model in
            model.review.setExpanded(true, "Korean")
        }),
        ("review-synced", .review, { model in Task { @MainActor in await model.review.sync() } }, { _ in }),
        ("review-decks-narrow", .review, { _ in resizeMain(to: Layout.windowMin) }, { _ in resizeMain(to: nil) }),
        ("review-narrow", .review, { model in
            resizeMain(to: Layout.windowMin)
            Task { @MainActor in await model.review.start(); model.review.reveal() }
        }, { model in
            model.review.stop()
            resizeMain(to: nil)
        }),
        ("stats-narrow", .stats, { _ in resizeMain(to: Layout.windowMin) }, { _ in resizeMain(to: nil) }),
        ("stats-mined", .stats, { model in model.statsCategory = .mined }, { model in model.statsCategory = .activity }),
        ("stats-added", .stats, { model in model.statsCategory = .added }, { model in model.statsCategory = .activity }),
        ("stats-grammar", .stats, { model in model.statsCategory = .grammar }, { model in model.statsCategory = .activity }),
        ("stats-bottom", .stats, { model in model.statsReveal = "milestones" }, { model in model.statsReveal = nil }),
        ("stats-narrow-bottom", .stats, { model in
            resizeMain(to: Layout.windowMin)
            model.statsReveal = "milestones"
        }, { model in
            model.statsReveal = nil
            resizeMain(to: nil)
        }),
        // A day's label on the top row (shown below the cell) and lower down: the grid must not move.
        ("stats-hover-top", .stats, { model in model.statsPreviewsDay = 7 * 30 }, { model in model.statsPreviewsDay = nil }),
        ("stats-hover", .stats, { model in model.statsPreviewsDay = 7 * 44 + 5 }, { model in model.statsPreviewsDay = nil }),
        ("stats-empty", .stats, { model in model.statsPreviewsEmpty = true }, { model in model.statsPreviewsEmpty = false }),
        // The welcome tour (S-034): every step, a few answers, the narrowest window.
        ("tour-welcome", .mine, { model in showTour(model, .welcome) }, { model in model.showsTour = false }),
        ("tour-demo", .mine, { model in showTour(model, .demo) }, { model in model.showsTour = false }),
        ("tour-places", .mine, { model in showTour(model, .places) }, { model in model.showsTour = false }),
        ("tour-japanese", .mine, { model in
            showTour(model, .japanese)
            model.tour.readsJapanese = true
        }, { model in model.showsTour = false }),
        ("tour-dictionaries", .mine, { model in showTour(model, .dictionaries) }, { model in model.showsTour = false }),
        ("tour-dictionaries-empty", .mine, { model in
            showTour(model, .dictionaries)
            model.previewsNoDictionaries = true
        }, { model in
            model.previewsNoDictionaries = false
            model.showsTour = false
        }),
        ("tour-dictionaries-choose", .mine, { model in
            showTour(model, .dictionaries)
            model.tour.isChoosing = true
        }, { model in model.showsTour = false }),
        ("tour-reader", .mine, { model in showTour(model, .reader) }, { model in model.showsTour = false }),
        ("tour-reader-kiwi", .mine, { model in
            showTour(model, .reader)
            model.reader.usesKiwi = true
        }, { model in
            model.reader.usesKiwi = false
            model.showsTour = false
        }),
        ("tour-media", .mine, { model in showTour(model, .media) }, { model in model.showsTour = false }),
        ("tour-anki", .mine, { model in
            showTour(model, .anki)
            model.anki.preview(.addOnMissing)
        }, { model in
            model.showsTour = false
            Task { await model.anki.check() }
        }),
        ("tour-lookup", .mine, { model in showTour(model, .lookup) }, { model in model.showsTour = false }),
        ("tour-decks", .mine, { model in showTour(model, .decks) }, { model in model.showsTour = false }),
        ("tour-done", .mine, { model in showTour(model, .done) }, { model in model.showsTour = false }),
        ("tour-narrow", .mine, { model in
            showTour(model, .dictionaries)
            resizeMain(to: Layout.windowMin)
        }, { model in
            // Only resize here; the next state ends the tour once the window has settled.
            // Doing both in one pass rebuilt the toolbar mid-resize and AppKit threw.
            _ = model
            resizeMain(to: nil)
        }),
        ("menubar-panel", .mine, { model in model.previewsMenuBar = true }, { model in model.previewsMenuBar = false }),
        ("lookup-popup", .mine, { model in
            model.showsTour = false
            model.lookup.preview(HoverLookup.sample)
            model.previewsLookup = true
        }, { model in
            model.previewsLookup = false
            model.lookup.preview(nil)
        }),
        ("whats-new", .mine, { model in
            model.showsTour = false
            model.showsWhatsNew = true
        }, { model in model.showsWhatsNew = false }),
        ("download-dictionaries", .mine, { model in
            model.showsTour = false
            model.showsDownloads = true
        }, { model in model.showsDownloads = false }),
        ("stats-tip", .stats, { model in model.previewsTips = true }, { model in model.previewsTips = false }),
        // The clock button's popover, and the sheet with every text.
        ("sessions", .mine, { model in model.showsRecentSessions = true }, { model in model.showsRecentSessions = false }),
        ("sessions-all", .mine, { model in model.showsAllSessions = true }, { model in model.showsAllSessions = false }),
    ]

    /// An import in progress and one that failed, for Settings > Dictionaries.
    private static func showImports(_ model: AppModel) {
        var job = DictionaryLibrary.ImportJob(fileName: "ipa.zip")
        job.fraction = 0.42
        job.isWaiting = false
        job.entries = 105_300
        var failed = DictionaryLibrary.ImportJob(fileName: "Yomichan Dictionaries.zip")
        failed.error = DictionaryError.notYomichan("Yomichan Dictionaries.zip").localizedDescription
        model.library.jobs = [job, failed]
    }

    private static func showTour(_ model: AppModel, _ step: TourStep) {
        model.tour.reset()
        model.tour.step = step
        model.showsTour = true
    }

    private static var savedFrame: NSRect?

    /// Shrinks the main window to `size` (its content), or restores it with nil.
    private static func resizeMain(to size: CGSize?) {
        guard let window = NSApp.windows.first(where: { $0.canBecomeMain && !$0.isSheet }) else { return }
        if let size {
            savedFrame = window.frame
            window.setContentSize(size)
        } else if let frame = savedFrame {
            window.setFrame(frame, display: true)
            savedFrame = nil
        }
    }

    /// Captures the real window with screencapture, so glass, sidebars, and
    /// materials look exactly as on screen. That needs Screen Recording
    /// permission for the app that started this one (your terminal, or Claude).
    /// Without it, falls back to drawing the view hierarchy, which leaves
    /// sidebars and glass blank.
    private static func capture(to path: String, window: NSWindow? = nil) {
        // Another app can hide this one while snapshots run (computer use hides
        // apps it does not control). Hidden windows cannot be captured.
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        guard let window = window ?? NSApp.windows.first(where: { $0.canBecomeMain && !$0.isSheet }) else {
            print("SNAPSHOT no window")
            return
        }
        // Active, like a window someone is using: real accent colors and focus rings.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        let size = window.contentView?.bounds.size ?? .zero
        GridProbes.shared.write(to: path.replacingOccurrences(of: ".png", with: "-layout.json"), window: size)
        try? FileManager.default.removeItem(atPath: path)
        // The first capture of a run sometimes misses the window. Try three times.
        for _ in 1...3 {
            let shot = Process()
            shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            shot.arguments = ["-x", "-o", "-l", String(window.windowNumber), path]
            try? shot.run()
            shot.waitUntilExit()
            if FileManager.default.fileExists(atPath: path) {
                print("SNAPSHOT \(path)")
                return
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
            print("SNAPSHOT \(path) (fallback: no Screen Recording permission, sidebars and glass are blank)")
        }
    }
}
