import AppKit
import Foundation
import SwiftData
import KkulKit

/// One paste on the Mine page with the words found in it (glossary: Session).
@Model
final class MiningSession {
    var uid: UUID = UUID()
    var text: String = ""
    var createdAt: Date = Date.now
    /// Hangul chunks no dictionary explained, joined by newlines.
    var notInDictionaryText: String = ""
    /// Words added from hover lookup collect in one of these per day.
    var isLookups: Bool = false
    /// The text as Kkul read it (TextReading as JSON): every word's place, for status colors
    /// and the comprehension score (S-039). Empty for texts mined before it existed.
    /// Not `.externalStorage`: adding such an attribute to an existing store fails the upgrade
    /// ("Cannot migrate store in-place") and Kkul wouldn't open.
    var readingData: Data = Data()

    var reading: TextReading? {
        get { readingData.isEmpty ? nil : try? JSONDecoder().decode(TextReading.self, from: readingData) }
        set { readingData = newValue.flatMap { try? JSONEncoder().encode($0) } ?? Data() }
    }
    @Relationship(deleteRule: .cascade, inverse: \Word.session) var words: [Word] = []

    init(text: String) {
        self.text = text
    }

    var notInDictionary: [String] {
        notInDictionaryText.isEmpty ? [] : notInDictionaryText.components(separatedBy: "\n")
    }

    /// The first line with Korean in it, for previews and the Sessions list.
    var title: String {
        text.components(separatedBy: .newlines)
            .first { $0.unicodeScalars.contains(where: Hangul.isSyllable) }?
            .trimmingCharacters(in: .whitespaces) ?? "Untitled"
    }

    var sortedWords: [Word] { words.sorted { $0.order < $1.order } }
}

/// One vocabulary item in dictionary form, found in pasted text (glossary: Word).
@Model
final class Word {
    var uid: UUID = UUID()
    /// Dictionary form, like 먹다.
    var korean: String
    /// How it appeared in the text, like 먹었어요.
    var form: String = ""
    /// Every sense, one per line.
    var translation: String = ""
    var shortTranslation: String = ""
    /// Japanese equivalents (second translation), joined by "、".
    var japanese: String = ""
    var sentence: String = ""
    /// The picture for the card (a Pixabay image URL), or "".
    var pictureURL: String = ""
    /// The user removed the picture; don't look for another.
    var pictureRemoved: Bool = false
    var partOfSpeech: String = ""
    var pronunciation: String = ""
    /// Other dictionary forms the text could be, joined by ", ".
    var alternatives: String = ""
    var frequencyRank: Int = 0
    var count: Int = 1
    /// WordLevel raw value.
    var level: String = WordLevel.advanced.rawValue
    /// WordStatus raw value.
    var status: String = WordStatus.new.rawValue
    var isTicked: Bool = true
    var order: Int = 0
    var ankiNoteID: Int = 0
    var errorMessage: String = ""
    var createdAt: Date = Date.now
    var session: MiningSession?

    init(korean: String) {
        self.korean = KoreanText.clean(korean)
    }

    var wordLevel: WordLevel {
        get { WordLevel(rawValue: level) ?? .advanced }
        set { level = newValue.rawValue }
    }

    var wordStatus: WordStatus {
        get { WordStatus(rawValue: status) ?? .new }
        set { status = newValue.rawValue }
    }

    var senses: [String] { translation.isEmpty ? [] : translation.components(separatedBy: "\n") }
}

/// How well you know a word, by its dictionary form (S-039). Only what Anki can't tell is
/// stored: your own mark, when you first met the word, and when Kkul added it. Learning comes
/// from the Anki deck at runtime (WordStates).
@Model
final class WordMark {
    @Attribute(.unique) var lemma: String = ""
    /// WordMarkKind raw value: none, known, ignored.
    var mark: String = WordMarkKind.none.rawValue
    /// First met in a mined text or a hover lookup.
    var seenAt: Date?
    /// Kkul added it to Anki (cleared by Remove from Anki).
    var addedAt: Date?
    var updatedAt: Date = Date.now

    init(lemma: String) {
        self.lemma = lemma
    }

    var markKind: WordMarkKind {
        get { WordMarkKind(rawValue: mark) ?? .none }
        set { mark = newValue.rawValue }
    }
}

/// A word the user unticked (old; S-039 keeps unticked words as Ignored in WordMark instead,
/// and backfills these once).
@Model
final class SkippedWord {
    var korean: String = ""
    var createdAt: Date = Date.now

    init(korean: String) {
        self.korean = korean
    }
}

/// One entry of the study log (S-033). It lives apart from texts and words, so deleting a
/// text keeps the history the Stats page shows.
@Model
final class StudyEvent {
    /// StudyKind raw value.
    var kind: String = StudyKind.mined.rawValue
    var date: Date = Date.now
    /// What it's about, to undo it: the word's uid, the session's uid, or the grammar mark id.
    var ref: String = ""
    /// The word's dictionary form for added words, the mark id for grammar.
    var subject: String = ""
    /// Characters in the text for mined texts; 1 otherwise.
    var amount: Int = 1
    /// WordLevel raw value for added words, or "".
    var level: String = ""
    var frequencyRank: Int = 0

    init(kind: StudyKind, date: Date = .now, ref: String, subject: String = "") {
        self.kind = kind.rawValue
        self.date = date
        self.ref = ref
        self.subject = subject
    }

    var record: StudyRecord? {
        guard let kind = StudyKind(rawValue: kind) else { return nil }
        return StudyRecord(kind: kind, date: date, subject: subject.isEmpty ? ref : subject, amount: amount,
                           level: WordLevel(rawValue: level), frequencyRank: frequencyRank)
    }
}

/// How well the user knows a grammar point (S-024). Points with no mark are New.
@Model
final class GrammarMark {
    @Attribute(.unique) var pointID: String = ""
    /// GrammarStatus raw value.
    var status: String = GrammarStatus.new.rawValue
    /// The note in Anki, or 0 when it hasn't been added (S-025).
    var ankiNoteID: Int = 0
    var updatedAt: Date = Date.now

    init(pointID: String) {
        self.pointID = pointID
    }

    var grammarStatus: GrammarStatus {
        get { GrammarStatus(rawValue: status) ?? .new }
        set { status = newValue.rawValue }
    }
}

enum GrammarStatus: String, CaseIterable, Identifiable {
    case new, learning, known
    var id: String { rawValue }
    var title: String {
        switch self {
        case .new: "New"
        case .learning: "Learning"
        case .known: "Known"
        }
    }
    var symbol: String {
        switch self {
        case .new: "circle"
        case .learning: "circle.lefthalf.filled"
        case .known: "checkmark.circle.fill"
        }
    }
}

/// Where a word stands (glossary: Word states).
enum WordStatus: String {
    /// Not in the Korean deck yet.
    case new
    /// Found in the Korean deck, so hidden.
    case alreadyInAnki
    /// Anki couldn't be asked.
    case notChecked
    /// Sent to Anki.
    case added
    /// Anki refused it; errorMessage says why.
    case failed
}

/// The main window's pages. Mine is one tab; the grammar lists share the
/// Grammar tab. Snapshot mode walks through every case.
enum Page: String, CaseIterable, Identifiable {
    case mine
    #if PRIVATE_COURSE
    case grammar
    #endif
    case grammarOfficial, review, stats

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mine: "Mine"
        #if PRIVATE_COURSE
        case .grammar: CourseNames.pageTitle
        #endif
        case .grammarOfficial: "Official (NIKL)"
        case .review: "Review"
        case .stats: "Stats"
        }
    }

    var symbol: String {
        switch self {
        case .mine: "text.magnifyingglass"
        #if PRIVATE_COURSE
        case .grammar: "play.rectangle"
        #endif
        case .grammarOfficial: "building.columns"
        case .review: PageTab.review.symbol
        case .stats: PageTab.stats.symbol
        }
    }

    var tab: PageTab {
        switch self {
        case .mine: .mine
        #if PRIVATE_COURSE
        case .grammar: .grammar
        #endif
        case .grammarOfficial: .grammar
        case .review: .review
        case .stats: .stats
        }
    }
}

/// The tabs in the toolbar.
enum PageTab: String, CaseIterable, Identifiable {
    case mine, grammar, review, stats

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mine: "Mine"
        case .grammar: "Grammar"
        case .review: "Review"
        case .stats: "Stats"
        }
    }

    var symbol: String {
        switch self {
        case .mine: "text.magnifyingglass"
        case .grammar: "text.book.closed"
        case .review: "rectangle.stack"
        case .stats: "chart.bar"
        }
    }
}

/// Past texts: the clock button in the toolbar, and the full list in a sheet.
enum Sessions {
    static let symbol = "clock"
}

extension Page {
    /// The grammar list a page shows, or nil for other pages (S-027).
    var grammarSource: GrammarSource? {
        switch self {
        #if PRIVATE_COURSE
        case .grammar: .course
        #endif
        case .grammarOfficial: .nikl
        default: nil
        }
    }

    init(_ source: GrammarSource) {
        #if PRIVATE_COURSE
        self = source == .course ? .grammar : .grammarOfficial
        #else
        self = .grammarOfficial
        #endif
    }
}

/// What the window showed, so a relaunch comes back to it: the page, the open text, the
/// details panel and the selected grammar point (HIG: restore UI state, never data).
/// Test and snapshot runs neither read nor write it.
private enum UIMemory {
    static func string(_ key: String) -> String? {
        Store.isOverridden ? nil : UserDefaults.standard.string(forKey: key)
    }
    static func bool(_ key: String) -> Bool {
        Store.isOverridden ? false : UserDefaults.standard.bool(forKey: key)
    }
    static func int(_ key: String) -> Int {
        Store.isOverridden ? 0 : UserDefaults.standard.integer(forKey: key)
    }
    static func set(_ value: Any?, _ key: String) {
        guard !Store.isOverridden else { return }
        if let value { UserDefaults.standard.set(value, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
    }
}

/// App-wide state that menus, toolbars, and views share.
@Observable
final class AppModel {
    let container: ModelContainer
    let library = DictionaryLibrary(url: Store.dictionaryURL)
    /// Downloads from Kkul's selection of dictionaries (⇧⌘D).
    let downloads: DictionaryDownloads
    let anki = AnkiLink()
    /// The Review tab: Anki's decks and studying them (S-041).
    let review = ReviewModel()
    /// Pages built so far; they stay built, hidden, so switching back is instant (PageStack).
    var builtPages: Set<Page> = []
    var page: Page = UIMemory.string("ui.page").flatMap(Page.init(rawValue:)) ?? .mine {
        didSet {
            #if PRIVATE_COURSE
            // The private course turned off (Settings > Grammar): its page is the official list.
            if page == .grammar, !showsCourse { page = .grammarOfficial; return }
            #endif
            if page.grammarSource != nil { lastGrammarPage = page }
            builtPages.formUnion([oldValue, page])
            UIMemory.set(page.rawValue, "ui.page")
            syncMenu()
        }
    }
    /// The grammar list the Grammar tab returns to.
    #if PRIVATE_COURSE
    private(set) var lastGrammarPage: Page = UIMemory.string("ui.page") == Page.grammarOfficial.rawValue ? .grammarOfficial : .grammar
    #else
    private(set) var lastGrammarPage: Page = .grammarOfficial
    #endif
    /// The tab showing in the toolbar. Grammar reopens the last grammar list.
    var tab: PageTab {
        get { page.tab }
        set {
            guard newValue != tab else { return }
            switch newValue {
            case .mine: page = .mine
            case .grammar:
                #if PRIVATE_COURSE
                page = showsCourse ? lastGrammarPage : .grammarOfficial
                #else
                page = .grammarOfficial
                #endif
            case .review: page = .review
            case .stats: page = .stats
            }
        }
    }
    /// The clock button's list of recent texts, and the sheet with all of them.
    var showsRecentSessions = false
    var showsAllSessions = false
    /// The Stats page's daily grid (kept while switching tabs).
    var statsCategory: StatsCategory = .activity
    /// Scrolls the Stats page to a card ("milestones"); snapshot runs set it.
    var statsReveal: String?
    /// Snapshot runs only: show the Stats page as if nothing were logged yet.
    var statsPreviewsEmpty = false
    /// Snapshot runs only: show the label of this grid day (its index), as if hovered.
    var statsPreviewsDay: Int?
    /// The selected word on the Mine page.
    var selection: UUID?
    /// The text in the Mine page's editor.
    var draft: String = "" { didSet { syncMenu() } }
    /// The session the Mine page shows, or nil while editing text.
    var currentSessionID: UUID? = UIMemory.string("ui.session").flatMap(UUID.init(uuidString:)) {
        didSet {
            UIMemory.set(currentSessionID?.uuidString, "ui.session")
            syncMenu()
        }
    }
    var isFinding = false { didSet { syncMenu() } }
    var isCheckingAnki = false
    var isAdding = false
    @ObservationIgnored var cancelAddingFlag: CancelFlag?
    /// Card audio: on or off, and which Korean voice.
    var addsAudio: Bool = UserDefaults.standard.object(forKey: "audio.enabled") as? Bool ?? true {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(addsAudio, forKey: "audio.enabled") } }
    }
    var voice: String = UserDefaults.standard.string(forKey: "audio.voice") ?? SpeechAudio.defaultVoice {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(voice, forKey: "audio.voice") } }
    }
    /// Card pictures from Pixabay: on or off, and the API key (Keychain; APP_PIXABAY_KEY for tests).
    /// The Japanese meaning on cards, when a Japanese dictionary gives one.
    var addsJapanese: Bool = UserDefaults.standard.object(forKey: "cards.japanese") as? Bool ?? true {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(addsJapanese, forKey: "cards.japanese") } }
    }
    #if PRIVATE_COURSE
    /// The private course next to the official list. Off: Grammar shows only the official list.
    var showsCourse: Bool = UserDefaults.standard.object(forKey: "grammar.showsCourse") as? Bool ?? true {
        didSet {
            if !Store.isOverridden { UserDefaults.standard.set(showsCourse, forKey: "grammar.showsCourse") }
            if !showsCourse, page == .grammar { page = .grammarOfficial }
            grammarCache = [:]
            syncMenu()
        }
    }
    #endif
    /// The tour's answers and progress.
    let tour = Tour()
    /// Standard or Kiwi, and Kiwi's model (S-037).
    let reader = KiwiReader()
    /// Every word's status: New, Seen, Learning, Known, Ignored (S-039).
    @ObservationIgnored lazy var words = WordStates(container: container)
    /// With Hover Lookup on, closing the window keeps Kkul in the menu bar (S-038).
    var keepsInMenuBar: Bool = UserDefaults.standard.object(forKey: "background.menuBar") as? Bool ?? true {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(keepsInMenuBar, forKey: "background.menuBar") } }
    }
    /// Kkul stays running in the menu bar when its window closes: only while lookup is on.
    var staysInMenuBar: Bool { lookup.isEnabled && keepsInMenuBar }
    /// True while the main window is open (the Dock icon shows only then, when Kkul can stay in the background).
    var isMainWindowOpen = true
    /// Shift-hover lookup in any app (S-036).
    @ObservationIgnored lazy var lookup: HoverLookup = {
        let lookup = HoverLookup(dictionaryURL: Store.dictionaryURL)
        lookup.model = self
        return lookup
    }()
    /// The welcome tour fills the window instead of the pages (Help > Kkul Tour).
    var showsTour = false { didSet { syncMenu() } }
    /// The tour ran to the end or was skipped once, so it doesn't open by itself again.
    var hasSeenTour: Bool = UIMemory.bool("tour.seen") {
        didSet { UIMemory.set(hasSeenTour, "tour.seen") }
    }
    /// The last What's New edition shown (WhatsNew.edition).
    var whatsNewSeen: Int = UIMemory.int("whatsNew.seen") {
        didSet { UIMemory.set(whatsNewSeen, "whatsNew.seen") }
    }
    var showsWhatsNew = false
    /// Download Dictionaries, from the File menu (Settings and the tour open their own).
    var showsDownloads = false

    /// File › Download Dictionaries… (⇧⌘D): the sheet, on the main window.
    func showDownloads() {
        showsDownloads = true
        Background.showMainWindow(self, open: nil)
    }
    /// Snapshot runs only: show the first-visit tips.
    var previewsTips = false
    /// Snapshot runs only: the tour's Dictionaries step as someone with none sees it.
    var previewsNoDictionaries = false
    /// Snapshot runs only: show the hover popup in the window.
    var previewsLookup = false
    /// Snapshot runs only: show the menu bar drop's panel in the window.
    var previewsMenuBar = false
    /// One-time tips already shown, by page.
    var seenTips: Set<String> = Set(UIMemory.string("tips.seen")?.split(separator: ",").map(String.init) ?? []) {
        didSet { UIMemory.set(seenTips.sorted().joined(separator: ","), "tips.seen") }
    }
    var addsPictures: Bool = UserDefaults.standard.object(forKey: "pictures.enabled") as? Bool ?? true {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(addsPictures, forKey: "pictures.enabled") } }
    }
    var pixabayKey: String = ProcessInfo.processInfo.environment["APP_PIXABAY_KEY"]
        ?? (Store.isOverridden ? "" : Keychain.read("pixabay") ?? "") {
        didSet { if !Store.isOverridden { Keychain.write(pixabayKey, for: "pixabay") } }
    }
    var isFindingPictures = false
    /// The picture whose text is in the editor (S-022), shown above it.
    var sourcePicture: NSImage?
    var isReadingPicture = false
    /// Why there are no pictures, shown once above the list.
    var pictureProblem: String?
    var addProgress: (done: Int, total: Int) = (0, 0)
    var addSummary: String?
    /// Rewards (owner's picks, 2026-11-21). Bumped when an add starts: honey drips into the button.
    var dripTrigger = 0
    /// Bumped when an add finishes with cards added: the mascot cheers and the checks land.
    var addCelebration = 0
    /// How many words the last add put in Anki, for the mascot's line.
    var lastAddedCount = 0
    /// Words just added, in list order, so their checks land in a wave. Cleared after the reward.
    var justAdded: [UUID: Int] = [:]
    /// The session Find Words just made: its list arrives with the honey sweep (3C).
    var revealSessionID: UUID?
    /// Remove from Anki (undoing Add to Anki): the question is showing, a removal is running.
    var confirmsRemovingWords = false
    var isRemoving = false
    /// The word whose short translation is being edited in its row.
    var editingWordID: UUID?
    var findError: String?
    /// The full text floats over a narrow Mine page (S-040). Wide, the text has its own column.
    var showsWholeText = false {
        didSet { syncMenu() }
    }
    /// Mine shows the text in its own column (wide enough); set by MinePage.
    var showsTextColumn = false
    /// The sentence to bring into view in Mine's text (the Sentence box in the details).
    var textJump: TextJump?
    var showsInspector = UIMemory.bool("ui.inspector") {
        didSet {
            UIMemory.set(showsInspector, "ui.inspector")
            syncMenu()
        }
    }
    /// Per grammar list: the point it shows, its search, and its filter (S-023, S-027).
    var grammarSelections: [GrammarSource: String] = Dictionary(uniqueKeysWithValues: GrammarSource.allCases.map { source in
        (source, UIMemory.string("ui.grammar.\(source.rawValue)") ?? GrammarCatalog.of(source).points.first?.id ?? "")
    }) {
        didSet {
            for (source, id) in grammarSelections { UIMemory.set(id, "ui.grammar.\(source.rawValue)") }
            syncMenu()
        }
    }
    var grammarSearches: [GrammarSource: String] = [:]
    /// Per grammar list, the trail's state: the checkpoint whose lesson page is open (none
    /// shows the trail), the checkpoint whose card is popped up, and one to scroll to.
    var openCheckpoints: [GrammarSource: String] = [:] { didSet { syncMenu() } }
    var trailPopovers: [GrammarSource: String] = [:]
    var trailScrollRequests: [GrammarSource: String] = [:]
    /// Per grammar list, the checkpoint Kkul was last seen standing on, so a newly done lesson
    /// shows him walking on (TrailWalk.swift). Remembered across launches.
    var trailKkulAt: [GrammarSource: String] = Dictionary(uniqueKeysWithValues: GrammarSource.allCases.compactMap { source in
        UIMemory.string("ui.trail.kkul.\(source.rawValue)").map { (source, $0) }
    }) {
        didSet { for (source, id) in trailKkulAt { UIMemory.set(id, "ui.trail.kkul.\(source.rawValue)") } }
    }
    /// The walk playing on each trail, if any: one, or a region's stamp and the walk into the next.
    var trailWalks: [GrammarSource: [TrailWalk]] = [:]
    /// Snapshot runs hold a walk still this many seconds in.
    var trailWalkFreeze: TimeInterval?
    var isAddingGrammar = false
    var grammarSummary: String?
    var confirmsRemovingGrammar = false
    /// Grammar found per session, worked out once (S-026).
    @ObservationIgnored var grammarCache: [UUID: [GrammarFinder.Match]] = [:]
    /// Settings reopens on the last tab. Test and snapshot runs leave it alone.
    var settingsTab: SettingsTab = SettingsTab(rawValue: UserDefaults.standard.string(forKey: "settings.tab") ?? "") ?? .anki {
        didSet { if !Store.isOverridden { UserDefaults.standard.set(settingsTab.rawValue, forKey: "settings.tab") } }
    }

    init(container: ModelContainer) {
        self.container = container
        downloads = DictionaryDownloads(library: library)
        review.app = self
        // The text open at last quit may have been deleted since: start on the editor.
        if currentSessionID != nil, currentSession == nil { currentSessionID = nil }
        syncMenu()
    }

    /// Views ask for the current session many times per update (the list, the footer,
    /// Add to Anki's checks), so it's fetched once per text, not on every call.
    var currentSession: MiningSession? {
        guard let id = currentSessionID else { return nil }
        if let cached = cachedSession, cached.uid == id, cached.modelContext != nil, !cached.isDeleted { return cached }
        let session = try? container.mainContext.fetch(FetchDescriptor<MiningSession>(predicate: #Predicate { $0.uid == id })).first
        cachedSession = session
        return session
    }
    @ObservationIgnored private var cachedSession: MiningSession?

    private func syncMenu() {
        MenuState.shared.update(canFindWords: canFindWords && currentSessionID == nil,
                                hasSession: currentSessionID != nil, showsInspector: showsInspector,
                                showsWholeText: showsWholeText)
        // Marks and Anki act on the point a lesson page shows; the trail itself has none selected.
        let lesson = page.grammarSource.flatMap { openCheckpoints[$0] } != nil
        let hasPoint = lesson && page.grammarSource.flatMap { grammarSelections[$0] } != nil
        #if PRIVATE_COURSE
        MenuState.shared.updateGrammar(hasPoint: hasPoint, showsCourse: showsCourse, onLesson: lesson,
                                       onTrail: page.grammarSource != nil)
        #else
        MenuState.shared.updateGrammar(hasPoint: hasPoint, onLesson: lesson, onTrail: page.grammarSource != nil)
        #endif
        MenuState.shared.updateTour(showsTour)
    }

    /// First run: no English dictionary or no Anki yet (S-020). APP_FIRST_RUN=1 shows it for snapshots.
    var previewFirstRun = ProcessInfo.processInfo.environment["APP_FIRST_RUN"] == "1"
    var needsSetup: Bool {
        previewFirstRun || !library.hasTranslations || (anki.state != .checking && !anki.state.isConnected)
    }

    var canFindWords: Bool {
        !isFinding && draft.unicodeScalars.contains(where: Hangul.isSyllable)
    }
}

/// Mirrors what menu items need, because SwiftUI menus don't observe @Observable models.
final class MenuState: ObservableObject {
    static let shared = MenuState()
    @Published private(set) var canFindWords = false
    @Published private(set) var hasSession = false
    @Published private(set) var showsInspector = false
    @Published private(set) var showsWholeText = false

    @Published private(set) var hasGrammarPoint = false
    /// A grammar lesson page is open (Back to Trail works), or a grammar page shows at all.
    @Published private(set) var onLessonPage = false
    @Published private(set) var onGrammarTrail = false
    #if PRIVATE_COURSE
    @Published private(set) var showsCourse = true
    #endif
    @Published private(set) var showsTour = false
    @Published var lookupEnabled = false
    /// Review (S-041): a card is on screen, and whether its answer shows.
    @Published private(set) var reviewing = false
    @Published private(set) var reviewCard = false
    @Published private(set) var reviewAnswer = false

    @Published private(set) var syncing = false

    func updateSync(busy: Bool) {
        if syncing != busy { syncing = busy }
    }

    func updateReview(studying: Bool, card: Bool, answer: Bool) {
        if reviewing != studying { reviewing = studying }
        if reviewCard != card { reviewCard = card }
        if reviewAnswer != answer { reviewAnswer = answer }
    }

    #if PRIVATE_COURSE
    func updateGrammar(hasPoint: Bool, showsCourse: Bool, onLesson: Bool, onTrail: Bool) {
        updateGrammar(hasPoint: hasPoint, onLesson: onLesson, onTrail: onTrail)
        if self.showsCourse != showsCourse { self.showsCourse = showsCourse }
    }
    #endif

    func updateGrammar(hasPoint: Bool, onLesson: Bool = false, onTrail: Bool = false) {
        if hasGrammarPoint != hasPoint { hasGrammarPoint = hasPoint }
        if onLessonPage != onLesson { onLessonPage = onLesson }
        if onGrammarTrail != onTrail { onGrammarTrail = onTrail }
    }

    func updateTour(_ shows: Bool) {
        if showsTour != shows { showsTour = shows }
    }

    func update(canFindWords: Bool, hasSession: Bool, showsInspector: Bool, showsWholeText: Bool) {
        if self.showsWholeText != showsWholeText { self.showsWholeText = showsWholeText }
        if self.canFindWords != canFindWords { self.canFindWords = canFindWords }
        if self.hasSession != hasSession { self.hasSession = hasSession }
        if self.showsInspector != showsInspector { self.showsInspector = showsInspector }
    }
}
