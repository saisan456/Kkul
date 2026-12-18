import AppKit
import KkulKit
import SwiftUI

/// Hover lookup (S-036): hold Shift on its own and point at Korean in any app, and the honey drop
/// pops up over the word with its dictionary form, meanings, pronunciation and level
/// (owner's picks, 2026-11-22: "C · Honey drop" popup, honey underline, above the word).
///
/// Shift counts only on its own: another key pressed while Shift is down (typing ㅆ, ㄲ, ㅒ, a
/// capital) turns lookup off until Shift is let go, so typing Korean never flickers popups.
@Observable
final class HoverLookup {
    /// On or off (Settings > Lookup, Words > Hover Lookup).
    var isEnabled: Bool = UserDefaults.standard.bool(forKey: "lookup.enabled") {
        didSet {
            if !Store.isOverridden { UserDefaults.standard.set(isEnabled, forKey: "lookup.enabled") }
            isEnabled ? start() : stop()
            MenuState.shared.lookupEnabled = isEnabled
            if let model { Background.lookupChanged(model) }
        }
    }
    /// Read pictures of text (video subtitles) when there's no real text under the pointer.
    var readsScreen: Bool = UserDefaults.standard.object(forKey: "lookup.screen") as? Bool ?? true {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(readsScreen, forKey: "lookup.screen") } }
    }
    private(set) var hasAccessibility = ScreenText.isTrusted
    private(set) var hasScreenRecording = ScreenText.canRecordScreen
    /// True while the watcher runs (enabled and allowed).
    private(set) var isRunning = false

    /// What the popup shows.
    private(set) var result: LookupResult?
    weak var model: AppModel?

    @ObservationIgnored private var tap: CFMachPort?
    @ObservationIgnored private var tapSource: CFRunLoopSource?
    @ObservationIgnored private var mouseMonitors: [Any] = []
    @ObservationIgnored private var shiftDown = false
    @ObservationIgnored private var cancelled = false
    @ObservationIgnored private var armed = false
    @ObservationIgnored private var lastLookup = Date.distantPast
    /// The word on screen (top-left coordinates), so moving within it does nothing.
    @ObservationIgnored private var wordRect: CGRect?
    @ObservationIgnored private var lookupTask: Task<Void, Never>?
    @ObservationIgnored private var pendingPoint: CGPoint?
    @ObservationIgnored private var isLookingUp = false
    @ObservationIgnored private var hideTask: Task<Void, Never>?
    /// Words the popup showed, marked Seen when it closes (never inside the key handler).
    @ObservationIgnored private var shownLemmas: Set<String> = []
    @ObservationIgnored private let engine: LookupEngine
    @ObservationIgnored private lazy var popup = LookupPanel()
    @ObservationIgnored private lazy var underline = UnderlinePanel()

    init(dictionaryURL: URL) {
        engine = LookupEngine(url: dictionaryURL)
    }

    // MARK: Starting and stopping

    func start() {
        refreshPermissions()
        lookupLog.notice("start: enabled \(self.isEnabled), accessibility \(self.hasAccessibility), screen \(self.hasScreenRecording), running \(self.isRunning)")
        guard isEnabled, hasAccessibility, !isRunning, !Store.isOverridden else { return }
        guard installTap() else {
            lookupLog.error("couldn't watch the keyboard (event tap refused)")
            return
        }
        lookupLog.notice("hover lookup started")
        let moved: (NSEvent) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged], handler: moved) {
            mouseMonitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved], handler: { event in moved(event); return event }) {
            mouseMonitors.append(local)
        }
        isRunning = true
        Task { await refreshKnownWords() }
    }

    func stop() {
        if let tapSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes) }
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        tap = nil
        tapSource = nil
        mouseMonitors.forEach(NSEvent.removeMonitor)
        mouseMonitors = []
        isRunning = false
        hide()
    }

    func refreshPermissions() {
        hasAccessibility = ScreenText.isTrusted
        hasScreenRecording = ScreenText.canRecordScreen
    }

    /// Asks for Accessibility, then starts as soon as it's allowed.
    func askForAccessibility() {
        ScreenText.askForAccessibility()
        Task {
            for _ in 0..<60 {
                try? await Task.sleep(for: .seconds(2))
                refreshPermissions()
                if hasAccessibility { start(); return }
            }
        }
    }

    func askForScreenRecording() {
        ScreenText.askForScreenRecording()
        Task {
            try? await Task.sleep(for: .seconds(2))
            refreshPermissions()
        }
    }

    /// Words in the Anki deck, for the popup's "In Anki" (the shared WordStates set).
    func refreshKnownWords() async {
        guard let model, model.anki.state.isConnected else { return }
        await model.words.refreshDeck(anki: model.anki.client, deck: model.anki.parentDeck,
                                      dictionaries: model.library.url, kiwi: model.reader.analyzer)
    }

    private func inDeck(_ words: [FoundWord]) -> Set<String> {
        Set(words.map(\.korean).filter { model?.words.isInDeck($0) == true })
    }

    /// Snapshot runs only: show a result without the pointer.
    func preview(_ result: LookupResult?) { self.result = result }

    /// A sample for snapshots: 갔어요 read as 가다, with 갈다 as the other match.
    static let sample = LookupResult(
        chunk: "갔어요", sentence: "오늘은 날씨가 좋아서 한강에 갔어요.",
        choices: [FoundWord(korean: "가다", form: "갔어요", sentence: "", partOfSpeech: "동사", dictionaryLevel: "초급",
                            senses: ["go", "leave; head for", "(of time) pass"], frequencyRank: 40, pronunciation: "[ka.da]",
                            alternatives: ["갈다"], count: 1, japanese: ["いく【行く】"]),
                  FoundWord(korean: "갈다", form: "갔어요", sentence: "", partOfSpeech: "동사", dictionaryLevel: "중급",
                            senses: ["change; replace", "grind; sharpen"], frequencyRank: 4200, pronunciation: "[kal.da]",
                            alternatives: [], count: 1)],
        index: 0, fromScreen: true, inAnki: [])

    // MARK: Keys

    private func installTap() -> Bool {
        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let lookup = Unmanaged<HoverLookup>.fromOpaque(refcon).takeUnretainedValue()
            let consumed = MainActor.assumeIsolated { lookup.handle(type: type, event: event) }
            return consumed ? nil : Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: CGEventMask(mask), callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        tapSource = source
        return true
    }

    /// Returns true when the key is Kkul's (a popup action) and shouldn't reach the app.
    private func handle(type: CGEventType, event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        case .flagsChanged:
            let flags = event.flags
            let others: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskSecondaryFn]
            let shift = flags.contains(.maskShift)
            if shift, !shiftDown {
                lookupLog.notice("shift down")
                shiftDown = true
                cancelled = !flags.intersection(others).isEmpty
                armed = false
                // A short wait, so a quick Shift tap (or Shift for a capital) does nothing.
                Task {
                    try? await Task.sleep(for: .milliseconds(60))
                    guard shiftDown, !cancelled else { return }
                    armed = true
                    pointerMoved(force: true)
                }
            } else if !shift {
                shiftDown = false
                armed = false
            } else if !flags.intersection(others).isEmpty {
                cancel()
            }
            return false
        case .keyDown:
            if shiftDown {
                cancel()
                return false
            }
            guard popup.isVisible, let result else { return false }
            let flags = event.flags.intersection([.maskCommand, .maskControl, .maskAlternate])
            let code = event.getIntegerValueField(.keyboardEventKeycode)
            if flags == .maskCommand, code == 8 { // ⌘C
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(result.word?.korean ?? result.chunk, forType: .string)
                return true
            }
            guard flags.isEmpty else { hide(); return false }
            switch code {
            case 0: add(); return true // A
            case 35: hear(); return true // P
            case 40: toggleMark(.known); return true // K
            case 34: toggleMark(.ignored); return true // I
            case 123: step(-1); return true // ←
            case 124: step(1); return true // →
            case 46: mineLine(); return true // M
            case 53: hide(); return true // Esc
            default:
                hide()
                return false
            }
        default:
            return false
        }
    }

    private func cancel() {
        cancelled = true
        armed = false
        hide()
    }

    // MARK: The pointer

    private func pointerMoved(force: Bool = false) {
        let cocoa = NSEvent.mouseLocation
        let point = Self.topLeft(cocoa)
        if shiftDown, armed, !cancelled {
            hideTask?.cancel()
            if let wordRect, wordRect.insetBy(dx: -1, dy: -1).contains(point), !force { return }
            let now = Date()
            guard force || now.timeIntervalSince(lastLookup) > 0.025 else { return }
            lastLookup = now
            lookUp(at: point)
        } else if popup.isVisible {
            // Keep the popup while the pointer is on the word or the popup, so its buttons work.
            let onPopup = popup.frame.insetBy(dx: -8, dy: -8).contains(cocoa)
            let onWord = wordRect?.insetBy(dx: -6, dy: -6).contains(point) ?? false
            if onPopup || onWord { hideTask?.cancel() } else { hideSoon() }
        }
    }

    /// Looks up the latest pointer position. A lookup already running finishes first (never
    /// cancelled by small moves), then the newest position runs, so the popup keeps up while moving.
    private func lookUp(at point: CGPoint) {
        pendingPoint = point
        guard !isLookingUp else { return }
        runNextLookup()
    }

    private func runNextLookup() {
        guard let point = pendingPoint else { return }
        pendingPoint = nil
        isLookingUp = true
        lookupTask = Task {
            await perform(at: point)
            isLookingUp = false
            if pendingPoint != nil, shiftDown, armed, !cancelled { runNextLookup() } else { pendingPoint = nil }
        }
    }

    private func perform(at point: CGPoint) async {
        let started = Date()
        let revision = model?.library.revision ?? 0
        let kiwi = model?.reader.analyzerForUse()
        var hit = ScreenText.accessibilityText(at: point)
        // Read the screen only where there's no text to ask for (video, pictures): it's slower.
        if hit == nil, readsScreen, hasScreenRecording {
            hit = await ScreenText.recognizedText(at: point)
        }
        guard !Task.isCancelled else { return }
        guard let hit, let (chunk, range) = HoverText.chunk(in: hit.text, at: hit.offset) else {
            if !(wordRect?.insetBy(dx: -4, dy: -4).contains(point) ?? false), !(shiftDown && popup.isVisible && pendingPoint != nil) { hide() }
            return
        }
        let rect = hit.bounds(range) ?? CGRect(x: point.x - 20, y: point.y - 10, width: 40, height: 20)
        // The same word as showing: nothing to do.
        if let result, result.chunk == chunk, let wordRect, wordRect.intersects(rect) { return }
        let sentence = HoverText.sentence(in: hit.text, around: hit.offset)
        let words = await engine.lookup(chunk, sentence: sentence, revision: revision, kiwi: kiwi)
        guard !Task.isCancelled, shiftDown || popup.isVisible else { return }
        let first = words.isEmpty ? [] : [words[0]]
        show(LookupResult(chunk: chunk, sentence: sentence, choices: first, index: 0, fromScreen: hit.fromScreen,
                          inAnki: inDeck(first)), over: rect)
        lookupLog.notice("chunk \(chunk, privacy: .public): \(words.map(\.korean), privacy: .public) in \(Int(Date().timeIntervalSince(started) * 1000)) ms\(hit.fromScreen ? " (screen)" : "", privacy: .public)")
        // Other matches come in after the popup shows.
        let alternatives = words.first?.alternatives ?? []
        guard !alternatives.isEmpty else { return }
        var more: [FoundWord] = []
        for alternative in alternatives {
            if let word = await engine.lookup(alternative, sentence: sentence, revision: revision, kiwi: nil).first { more.append(word) }
        }
        guard self.result?.chunk == chunk, var current = self.result else { return }
        current = LookupResult(chunk: chunk, sentence: sentence, choices: current.choices + more, index: current.index,
                               fromScreen: current.fromScreen, inAnki: inDeck(current.choices + more))
        self.result = current
        popup.resize()
    }

    // MARK: The popup

    private func show(_ result: LookupResult, over rect: CGRect) {
        self.result = result
        if let word = result.word { shownLemmas.insert(word.korean) }
        wordRect = rect
        guard let model else { return }
        // Above the word, unless it's near the top of its screen.
        let screenTop = NSScreen.screens.first { Self.topLeftFrame($0).intersects(rect) }.map { Self.topLeftFrame($0).minY } ?? 0
        let below = rect.minY - screenTop < Layout.lookupRoom
        popup.present(LookupPopup(lookup: self, tail: below ? .top : .bottom).environment(model), over: rect, below: below)
        underline.present(under: rect)
    }

    func hide() {
        hideTask?.cancel()
        pendingPoint = nil
        popup.dismiss()
        underline.dismiss()
        wordRect = nil
        result = nil
        if !shownLemmas.isEmpty {
            model?.words.markSeen(shownLemmas)
            shownLemmas = []
        }
    }

    private func hideSoon() {
        guard hideTask == nil || hideTask!.isCancelled else { return }
        hideTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            hide()
        }
    }

    // MARK: Actions

    func step(_ offset: Int) {
        guard var result, result.choices.count > 1 else { return }
        result.index = (result.index + offset + result.choices.count) % result.choices.count
        self.result = result
        if let word = result.word { shownLemmas.insert(word.korean) }
        popup.resize()
    }

    /// K marks the word Known, I ignores it; pressing it again takes it back (S-039).
    func toggleMark(_ mark: WordMarkKind) {
        guard let model, let word = result?.word else { return }
        let current = model.words.mark(of: word.korean)
        model.words.setMark(current == mark ? .none : mark, for: [word.korean])
    }

    func hear() {
        guard let word = result?.word, let model else { return }
        Speaker.speak(word.korean, voice: model.voice)
        result?.cheer += 1
    }

    func add() {
        guard let word = result?.word, let model, result?.isAdding == false, result?.isInAnki == false else { return }
        result?.isAdding = true
        Task {
            let error = await model.addLookedUpWord(word, sentence: result?.sentence ?? word.sentence)
            guard result?.word?.korean == word.korean else { return }
            result?.isAdding = false
            if let error {
                result?.problem = error
            } else {
                result?.inAnki.insert(word.korean)
                result?.cheer += 1
            }
            popup.resize()
        }
    }

    func mineLine() {
        guard let sentence = result?.sentence, let model else { return }
        hide()
        NSApp.activate()
        model.mine(sentence)
    }

    /// A screen's visible frame in top-left coordinates.
    static func topLeftFrame(_ screen: NSScreen) -> CGRect {
        let height = NSScreen.screens.first?.frame.maxY ?? 0
        let frame = screen.visibleFrame
        return CGRect(x: frame.minX, y: height - frame.maxY, width: frame.width, height: frame.height)
    }

    /// Accessibility's coordinates: origin at the top left of the main display.
    static func topLeft(_ cocoa: NSPoint) -> CGPoint {
        CGPoint(x: cocoa.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - cocoa.y)
    }
}

/// What the popup shows: the words read at the pointer, the one showing, and its Anki status.
struct LookupResult {
    let chunk: String
    let sentence: String
    let choices: [FoundWord]
    var index: Int
    let fromScreen: Bool
    var inAnki: Set<String>
    var isAdding = false
    var problem: String?
    /// Bumped to make the drop bounce.
    var cheer = 0

    var word: FoundWord? { choices.indices.contains(index) ? choices[index] : nil }
    var isInAnki: Bool { word.map { inAnki.contains($0.korean) } ?? false }
}

/// Looks words up off the main thread with its own dictionary connection.
actor LookupEngine {
    private let url: URL
    private var finder: WordFinder?
    private var revision = -1

    init(url: URL) { self.url = url }

    func lookup(_ chunk: String, sentence: String, revision: Int, kiwi: KiwiAnalyzer?) -> [FoundWord] {
        if finder == nil || revision != self.revision {
            finder = (try? DictionaryStore(url: url)).map { WordFinder(store: $0) }
            self.revision = revision
        }
        finder?.kiwi = kiwi
        return (try? finder?.lookup(chunk, sentence: sentence)) ?? []
    }
}
