import AppKit
import AVFoundation
import Foundation
import KkulKit
import SwiftData

/// The Review tab (S-041, S-042): Anki's decks with today's counts, and studying one of them
/// with Anki's own scheduler. Kkul keeps no due dates; every answer goes straight to Anki.
@Observable
final class ReviewModel {
    /// Whether the review area can show decks, or which one-line fix it shows instead.
    enum Availability: Equatable {
        case checking, ready, ankiNotOpen, tooOld
    }

    /// One row of the deck list, in Anki's tree order.
    struct DeckRow: Identifiable, Equatable {
        let name: String
        var id: String { name }
        /// The last part of the name ("1 Beginner").
        var title: String { name.components(separatedBy: "::").last ?? name }
        /// 0 for top-level decks.
        var depth: Int { name.components(separatedBy: "::").count - 1 }
        var counts: AnkiReview.DeckCounts
    }

    /// What Kkul knows about the word on a Kkul card: the side card (B2).
    struct WordDetails: Equatable {
        let level: WordLevel
        let sentence: String
        /// The word as it appears in the sentence, shown in bold.
        let form: String
        let minedAt: Date
        let alternatives: [String]
    }

    /// The card on screen.
    struct Card: Equatable {
        let id: String
        let rendered: AnkiReview.Rendered
        let prediction: AnkiReview.Prediction
        /// The note's `[sound:…]` files, in field order.
        let sounds: [String]
        let details: WordDetails?
        let shownAt: Date
    }

    /// Studying one deck.
    struct Study: Equatable {
        /// The deck name in Anki.
        let deck: String
        /// "Kkul words" or the deck's last name part.
        let title: String
        var counts: AnkiReview.DeckCounts
        var card: Card?
        var showsAnswer = false
        /// Cards answered in this sitting.
        var answered = 0
        var isDone: Bool { card == nil }
    }

    private(set) var availability: Availability = .checking
    private(set) var decks: [DeckRow] = []
    private(set) var kkulCounts: AnkiReview.DeckCounts?
    /// Folders open in the deck list, by deck name. Kept between launches; at first only the
    /// folders above Kkul's deck are open.
    private(set) var expanded: Set<String> = ReviewModel.savedExpanded() {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(Array(expanded).sorted(), forKey: "review.expandedDecks") } }
    }
    /// The selected row of the deck list; Return studies it.
    var selectedDeck: String?
    private(set) var study: Study? {
        didSet { MenuState.shared.updateReview(studying: study != nil, card: study?.card != nil, answer: study?.showsAnswer == true) }
    }
    private(set) var isBusy = false
    /// The last thing that went wrong, in a sentence.
    private(set) var problem: String?

    @ObservationIgnored weak var app: AppModel?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var audioCache: [String: Data] = [:]

    private var link: AnkiLink? { app?.anki }

    var client: AnkiReview {
        AnkiReview(url: URL(string: link?.address ?? "") ?? AnkiConnect.defaultURL)
    }

    /// The deck "Kkul words" studies: Kkul's folder, or the whole parent deck when the folder
    /// is empty in Settings (S-042).
    var kkulDeck: String { link?.kkulDeck ?? "Korean::Kkul" }
    /// True when Kkul's folder is empty in Settings, so "Kkul words" studies the parent deck.
    var kkulSharesParent: Bool { (link?.folderDeck ?? "Kkul").trimmingCharacters(in: .whitespaces).isEmpty }

    var isStudying: Bool { study != nil }

    // MARK: Deck list

    /// Reads the decks and their counts again.
    func refresh() async {
        guard let link, !isPreviewing else { return }
        if availability != .ready { availability = .checking }
        let connected = await link.check().isConnected
        // A snapshot preview started while Anki was asked: keep showing it.
        guard !isPreviewing else { return }
        guard connected else {
            availability = link.state == .addOnMissing ? .tooOld : .ankiNotOpen
            return
        }
        let review = client
        guard await review.isAvailable() else {
            availability = .tooOld
            return
        }
        do {
            let names = try await review.decks().map(\.name).filter { $0 != "Default" }.sorted(by: Self.treeOrder)
            // A hundred subdecks: ask for their counts side by side, not one after another.
            let counts = try await withThrowingTaskGroup(of: (String, AnkiReview.DeckCounts).self) { group in
                for name in names { group.addTask { (name, try await review.counts(deck: name)) } }
                var all: [String: AnkiReview.DeckCounts] = [:]
                for try await (name, value) in group { all[name] = value }
                return all
            }
            let rows = names.compactMap { name in counts[name].map { DeckRow(name: name, counts: $0) } }
            guard !isPreviewing else { return }
            decks = rows
            if let row = rows.first(where: { $0.name == kkulDeck }) {
                kkulCounts = row.counts
            } else {
                kkulCounts = try? await review.counts(deck: kkulDeck)
            }
            availability = .ready
            problem = nil
        } catch {
            problem = error.localizedDescription
            availability = (error as? AnkiConnect.Failure) == .notReachable ? .ankiNotOpen : .ready
        }
    }

    // MARK: Keys

    /// What a key does while studying. Plain keys never reach the menu bar (menus take only
    /// ⌘ shortcuts and special keys), so the study screen reads them itself.
    enum StudyKey: Equatable {
        case reveal, answer(AnkiReview.Rating), replay, back
    }

    nonisolated static func studyKey(_ characters: String, showsAnswer: Bool, isEscape: Bool) -> StudyKey? {
        if isEscape { return .back }
        switch characters.lowercased() {
        case " ": return showsAnswer ? .answer(.good) : .reveal
        case "\r": return showsAnswer ? .answer(.good) : .reveal
        case "1", "2", "3", "4":
            guard showsAnswer, let key = Int(characters) else { return nil }
            return .answer(AnkiReview.Rating.allCases[key - 1])
        case "r": return showsAnswer ? .replay : nil
        default: return nil
        }
    }

    /// Does a study key's action. False when the key means nothing right now.
    func perform(_ key: StudyKey) -> Bool {
        guard let study else { return false }
        switch key {
        case .back: stop()
        case .reveal:
            guard study.card != nil else { return false }
            reveal()
        case .answer(let rating):
            guard study.card != nil, study.showsAnswer else { return false }
            Task { await answer(rating) }
        case .replay:
            guard study.card != nil, study.showsAnswer else { return false }
            replay()
        }
        return true
    }

    @ObservationIgnored private var keyMonitor: Any?

    /// Space, Return, 1–4, R and Esc on the study screen, unless typing in a field.
    func startKeys(isShowing: @escaping () -> Bool) {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, isShowing(), self.study != nil,
                  event.modifierFlags.intersection([.command, .control, .option]).isEmpty,
                  !(event.window?.firstResponder is NSText),
                  let key = Self.studyKey(event.charactersIgnoringModifiers ?? "", showsAnswer: self.study?.showsAnswer == true,
                                          isEscape: event.keyCode == 53)
            else { return event }
            return self.perform(key) ? nil : event
        }
    }

    func stopKeys() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    // MARK: Sync

    /// Syncing with AnkiWeb through Anki, so the phone and this Mac match without opening Anki.
    enum SyncStatus: Equatable {
        case idle
        case syncing
        /// Anki asks, in its own window, whether this Mac or AnkiWeb wins a full sync.
        case waitingInAnki
        case done(Date)
        case failed(String)

        var isBusy: Bool { self == .syncing || self == .waitingInAnki }
    }

    private(set) var syncStatus: SyncStatus = .idle {
        didSet { MenuState.shared.updateSync(busy: syncStatus.isBusy) }
    }

    /// Runs Anki's own sync with AnkiWeb, then reloads the counts (and the queue while studying).
    func sync() async {
        guard !syncStatus.isBusy, let link else { return }
        syncStatus = .syncing
        guard await link.check().isConnected else {
            syncStatus = .failed("Anki isn't open.")
            return
        }
        let review = client
        do {
            let id = try await review.startSync()
            // A big first sync of media can take minutes; Anki shows its own progress.
            for _ in 0..<1_200 {
                switch try await review.syncState(id) {
                case .running:
                    if syncStatus != .syncing { syncStatus = .syncing }
                case .waitingForUser:
                    if syncStatus != .waitingInAnki { syncStatus = .waitingInAnki }
                case .done:
                    syncStatus = .done(.now)
                    if study?.card != nil, study?.showsAnswer == false {
                        try? await loadNext()
                    } else if let deck = study?.deck, study?.card == nil {
                        try? await client.select(deck: deck)
                        try? await loadNext()
                    }
                    await refresh()
                    return
                case .failed(let message):
                    syncStatus = .failed(message)
                    return
                }
                try await Task.sleep(nanoseconds: 250_000_000)
            }
            syncStatus = .failed("Anki is still syncing. Check Anki's window.")
        } catch {
            syncStatus = .failed(error.localizedDescription)
        }
    }

    /// One line for the button's help and the deck list: how the last sync went.
    var syncSummary: String {
        switch syncStatus {
        case .idle: "Sync your decks with AnkiWeb, like Anki's Sync button (⌥⌘Y)"
        case .syncing: "Syncing with AnkiWeb…"
        case .waitingInAnki: "Anki needs you: choose what to keep in Anki's window"
        case .done(let date): "Synced \(date.formatted(.relative(presentation: .named)))"
        case .failed(let message): "Couldn't sync: \(message)"
        }
    }

    // MARK: Folders

    /// The rows to show: every deck whose folders above it are all open.
    var visibleDecks: [DeckRow] {
        Self.visible(decks.map(\.name), expanded: expanded).compactMap { name in decks.first { $0.name == name } }
    }

    /// Names in tree order whose every parent in the list is in `expanded`.
    nonisolated static func visible(_ names: [String], expanded: Set<String>) -> [String] {
        let all = Set(names)
        return names.filter { name in
            let parts = name.components(separatedBy: "::")
            return (1..<max(parts.count, 1)).allSatisfy { count in
                let parent = parts.prefix(count).joined(separator: "::")
                return !all.contains(parent) || expanded.contains(parent)
            }
        }
    }

    func hasSubdecks(_ name: String) -> Bool {
        decks.contains { $0.name.hasPrefix(name + "::") }
    }

    func isExpanded(_ name: String) -> Bool { expanded.contains(name) }

    /// Opens or closes a folder. With `deep`, every folder inside it too (Option-click, as in Finder).
    func setExpanded(_ open: Bool, _ name: String, deep: Bool = false) {
        var names = [name]
        if deep { names += decks.map(\.name).filter { $0.hasPrefix(name + "::") && hasSubdecks($0) } }
        if open { expanded.formUnion(names) } else { expanded.subtract(names) }
        // A closed folder hides the selected subdeck: select the folder instead.
        if !open, let selected = selectedDeck, selected.hasPrefix(name + "::") { selectedDeck = name }
    }

    func expandAll() { expanded = Set(decks.map(\.name).filter(hasSubdecks)) }
    func collapseAll() {
        expanded = []
        if let selected = selectedDeck, selected.contains("::") { selectedDeck = selected.components(separatedBy: "::").first }
    }

    private static func savedExpanded() -> Set<String> {
        if !Store.isOverridden, let saved = UserDefaults.standard.stringArray(forKey: "review.expandedDecks") { return Set(saved) }
        // First time: open the way down to Kkul's deck (Korean), nothing else.
        let kkul = AnkiLink.join([UserDefaults.standard.string(forKey: "anki.parentDeck") ?? "Korean",
                                  UserDefaults.standard.string(forKey: "anki.folderDeck") ?? "Kkul"]).components(separatedBy: "::")
        return Set((1..<max(kkul.count, 1)).map { kkul.prefix($0).joined(separator: "::") })
    }

    /// Anki's deck browser order: parents before children, names compared part by part.
    nonisolated static func treeOrder(_ a: String, _ b: String) -> Bool {
        let left = a.components(separatedBy: "::"), right = b.components(separatedBy: "::")
        for (x, y) in zip(left, right) where x != y {
            return x.localizedStandardCompare(y) == .orderedAscending
        }
        return left.count < right.count
    }

    // MARK: Studying

    /// Starts studying `deck` (Kkul's deck when nil) from Anki's queue.
    func start(deck: String? = nil) async {
        let name = deck ?? kkulDeck
        let title = deck == nil || name == kkulDeck ? "Kkul words" : (name.components(separatedBy: "::").last ?? name)
        isBusy = true
        defer { isBusy = false }
        do {
            try await client.select(deck: name)
            study = Study(deck: name, title: title, counts: .init(new: 0, learning: 0, review: 0))
            try await loadNext()
        } catch {
            fail(error)
        }
    }

    /// Back to the deck list.
    func stop() {
        player?.stop()
        study = nil
        Task { await refresh() }
    }

    /// Space: shows the answer side and plays the card's audio. The question side stays silent,
    /// so the audio never gives the answer away.
    func reveal() {
        guard var current = study, let card = current.card, !current.showsAnswer else { return }
        current.showsAnswer = true
        study = current
        play(card.sounds)
    }

    /// 1–4: answers the card in Anki, then shows the next one.
    func answer(_ rating: AnkiReview.Rating) async {
        guard let current = study, let card = current.card, current.showsAnswer, !isBusy,
              // This showing of the card is answered already (the next card didn't load): never twice.
              answeredShowing != card.shownAt else { return }
        isBusy = true
        pressed = rating
        defer { isBusy = false; pressed = nil }
        let review = client
        do {
            let elapsed = Int(Date.now.timeIntervalSince(card.shownAt) * 1000)
            // A fresh token every time: Anki's expire after 10 minutes and whenever its collection
            // reopens (a sync), and an old one makes Anki refuse the answer.
            let fresh = try await review.predict(card: card.id)
            try await review.answer(card: card.id, rating: rating, token: fresh.stateToken, elapsedMs: min(elapsed, 60_000))
            answeredShowing = card.shownAt
            problem = nil
            confirm(rating, interval: card.prediction.answers.first { $0.rating == rating }?.interval)
            app?.logReviewed(cardID: card.id)
            study?.answered += 1
            // Edit > Undo Answer (⌘Z), in the window's own undo list.
            let undo = Background.mainWindow?.undoManager
            undo?.registerUndo(withTarget: self) { target in Task { await target.undo() } }
            undo?.setActionName("Answer")
            try await loadNext()
        } catch {
            fail(error)
        }
    }

    /// The answer key being sent to Anki, lit until the next card shows.
    private(set) var pressed: AnkiReview.Rating?

    /// The answer Anki just took, shown for a moment over the next card.
    struct Confirmation: Equatable {
        let rating: AnkiReview.Rating
        let interval: String?
        let id = UUID()
    }
    private(set) var confirmation: Confirmation?

    private func confirm(_ rating: AnkiReview.Rating, interval: String?) {
        let shown = Confirmation(rating: rating, interval: interval)
        confirmation = shown
        Task {
            try? await Task.sleep(for: .seconds(1.4))
            if confirmation == shown { confirmation = nil }
        }
    }

    /// The `shownAt` of the card showing that was answered, until the next card shows.
    @ObservationIgnored private var answeredShowing: Date?

    /// Study screen's Reload Card: asks Anki for the current card again after a problem.
    func reloadCard() async {
        guard study != nil, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            if let deck = study?.deck { try await client.select(deck: deck) }
            try await loadNext()
            problem = nil
        } catch {
            fail(error)
        }
    }

    /// ⌘Z: takes back the last answer in Anki and shows that card again.
    func undo() async {
        guard let current = study, current.answered > 0, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            try await client.undo()
            app?.unlogLastReview()
            study?.answered -= 1
            try await loadNext()
        } catch {
            fail(error)
        }
    }

    var canUndo: Bool { (study?.answered ?? 0) > 0 && !isBusy }

    /// R: plays the card's audio again, once the answer shows.
    func replay() {
        guard let study, let card = study.card, study.showsAnswer else { return }
        play(card.sounds)
    }

    private func loadNext() async throws {
        let review = client
        let queue = try await review.queue()
        study?.counts = queue.counts
        study?.showsAnswer = false
        guard let next = queue.cards.first else {
            study?.card = nil
            player?.stop()
            return
        }
        async let rendered = review.render(card: next.cardId)
        async let prediction = review.predict(card: next.cardId)
        let info = try await review.card(next.cardId)
        let note = try? await review.note(info.noteId)
        let sounds = note.map { Self.sounds(in: $0) } ?? []
        let side = try await rendered
        let withPictures = AnkiReview.Rendered(questionHtml: await inlinePictures(side.questionHtml),
                                               answerHtml: await inlinePictures(side.answerHtml), css: side.css)
        let card = Card(id: next.cardId, rendered: withPictures, prediction: try await prediction,
                        sounds: sounds, details: note.flatMap(details), shownAt: .now)
        player?.stop()
        lastPlayed = []
        study?.card = card
    }

    private func fail(_ error: Error) {
        problem = Self.explain(error.localizedDescription)
        if (error as? AnkiConnect.Failure) == .notReachable {
            study = nil
            availability = .ankiNotOpen
        }
    }

    /// Anki's own words, turned into what to do.
    nonisolated static func explain(_ message: String) -> String {
        switch message {
        case let text where text.contains("active GUI card"):
            "This card is open in Anki's own review screen. Leave it in Anki, then click Reload Card."
        case let text where text.contains("token is stale"):
            "Anki changed since this card loaded (a sync or another study session). Click Reload Card."
        case let text where text.contains("cannot be answered outside the reviewer"):
            "Anki won't answer this card here: it's suspended, buried or in a filtered deck. Click Reload Card."
        case let text where text.contains("Close the affected editor"):
            "Close Anki's Browse or Edit window, then try again."
        default: message
        }
    }

    // MARK: Card content

    /// The note's sound files in its note type's field order (Kkul cards: Audio).
    nonisolated static func sounds(in note: AnkiReview.Note) -> [String] {
        let order = note.noteType.name == NoteType.name ? NoteType.fields : note.fields.keys.sorted()
        return order.flatMap { AnkiReview.soundFiles(in: note.fields[$0] ?? "") }
    }

    /// How many `[anki:play:q:N]` (or `a`) placeholders a side has.
    nonisolated static func placeholders(in html: String, side: String) -> Int {
        html.components(separatedBy: "[anki:play:\(side):").count - 1
    }

    /// The side's HTML without Anki's audio placeholders (Kkul plays the audio itself).
    nonisolated static func displayHTML(_ html: String) -> String {
        html.replacing(/\[anki:play:[qa]:\d+\]/, with: "")
    }

    /// The side card for a Kkul word: the newest mined word with this dictionary form.
    private func details(_ note: AnkiReview.Note) -> WordDetails? {
        guard note.noteType.name == NoteType.name, let context = app?.container.mainContext else { return nil }
        let korean = AnkiConnect.hangulWords(in: note.fields["Korean"] ?? "").first ?? ""
        guard !korean.isEmpty else { return nil }
        var descriptor = FetchDescriptor<Word>(predicate: #Predicate { $0.korean == korean },
                                               sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        descriptor.fetchLimit = 1
        guard let word = try? context.fetch(descriptor).first else { return nil }
        return WordDetails(level: word.wordLevel, sentence: word.sentence, form: word.form.isEmpty ? word.korean : word.form, minedAt: word.createdAt,
                           alternatives: word.alternatives.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
    }

    // MARK: Pictures

    /// Card pictures live in Anki's media folder: fetch each one and put it in the page itself.
    private func inlinePictures(_ html: String) async -> String {
        var result = html
        for name in Self.pictureFiles(in: html) {
            guard let data = await mediaData(name) else { continue }
            result = result.replacingOccurrences(of: "src=\"\(name)\"", with: "src=\"\(Self.dataURI(data, name: name))\"")
        }
        return result
    }

    /// The local picture files a side shows (`<img src="file.jpg">`), not web or data URLs.
    nonisolated static func pictureFiles(in html: String) -> [String] {
        var seen = Set<String>()
        return html.matches(of: /<img[^>]*?src="([^"]+)"/).map { String($0.output.1) }
            .filter { !$0.contains(":") && seen.insert($0).inserted }
    }

    nonisolated static func dataURI(_ data: Data, name: String) -> String {
        let type = switch (name as NSString).pathExtension.lowercased() {
        case "png": "image/png"
        case "gif": "image/gif"
        case "webp": "image/webp"
        case "svg": "image/svg+xml"
        default: "image/jpeg"
        }
        return "data:\(type);base64,\(data.base64EncodedString())"
    }

    // MARK: Audio

    /// What Kkul last started playing, for the self-test.
    @ObservationIgnored private(set) var lastPlayed: [String] = []

    private func play(_ files: [String]) {
        player?.stop()
        lastPlayed = files
        guard let first = files.first else { return }
        Task {
            guard let data = await mediaData(first), let player = try? AVAudioPlayer(data: data) else { return }
            self.player = player
            player.play()
        }
    }

    private func mediaData(_ file: String) async -> Data? {
        if let cached = audioCache[file] { return cached }
        guard let data = try? await client.media(file), !data.isEmpty else { return nil }
        if audioCache.count > 50 { audioCache = [:] }
        audioCache[file] = data
        return data
    }

    // MARK: Snapshots

    /// Snapshot runs only: show a state without studying, until `endPreview`.
    func preview(_ availability: Availability) {
        isPreviewing = true
        self.availability = availability
    }

    /// Snapshot runs only: a flipped card with the study screen's problem line.
    func previewProblem(_ message: String) async {
        await start()
        reveal()
        // After the deck list's refresh from the last snapshot state, which clears problems.
        try? await Task.sleep(nanoseconds: 400_000_000)
        problem = message
    }

    /// Snapshot: the moment a key is pressed (lit) and its confirmation chip, held still.
    func previewPressed(_ rating: AnkiReview.Rating) async {
        await start()
        reveal()
        try? await Task.sleep(nanoseconds: 400_000_000)
        pressed = rating
        confirmation = Confirmation(rating: rating, interval: study?.card?.prediction.answers.first { $0.rating == rating }?.interval)
    }

    func endPreviewPressed() {
        pressed = nil
        confirmation = nil
    }

    func endPreview() {
        isPreviewing = false
        Task { await refresh() }
    }

    @ObservationIgnored private var isPreviewing = false
}

extension AppModel {
    /// A card answered in Review (S-041): it counts as a study day in Stats.
    func logReviewed(cardID: String) {
        container.mainContext.insert(StudyEvent(kind: .reviewed, ref: cardID))
        try? container.mainContext.save()
    }

    /// Undo in Review takes back the newest review event.
    func unlogLastReview() {
        let reviewed = StudyKind.reviewed.rawValue
        var descriptor = FetchDescriptor<StudyEvent>(predicate: #Predicate { $0.kind == reviewed },
                                                     sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.fetchLimit = 1
        if let event = try? container.mainContext.fetch(descriptor).first {
            container.mainContext.delete(event)
            try? container.mainContext.save()
        }
    }
}
