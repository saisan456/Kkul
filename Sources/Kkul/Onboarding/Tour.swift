import AppKit
import Foundation
import KkulKit
import SwiftData
import SwiftUI

/// The welcome tour's steps, in order (S-034). The drop guides each one.
enum TourStep: Int, CaseIterable, Identifiable {
    case welcome, demo, places, japanese, dictionaries, reader
    #if PRIVATE_COURSE
    case grammar
    #endif
    case media, anki, lookup, decks, done
    var id: Int { rawValue }

    /// The first and last screens put the drop large in the middle.
    var isHero: Bool { self == .welcome || self == .done }
    /// Steps you can skip without answering.
    var isOptional: Bool {
        #if PRIVATE_COURSE
        if self == .grammar { return true }
        #endif
        return [.japanese, .reader, .media, .lookup].contains(self)
    }
    /// Steps that can wait until later.
    var canWait: Bool { [.dictionaries, .anki].contains(self) }
}

#if PRIVATE_COURSE
/// Which grammar courses the Grammar tab shows.
enum TourGrammarChoice { case official, both }
#endif

/// A dictionary zip found in the Yomichan folder, before it's imported.
struct FoundDictionary: Identifiable, Hashable, Sendable {
    let url: URL
    let title: String
    var id: URL { url }

    /// A guess from the title until the import reads the entries.
    var guess: (kind: DictionaryInfo.Kind, japanese: Bool) {
        let name = title.lowercased()
        if ["freq", "cc100", "빈도"].contains(where: name.contains) { return (.frequency, false) }
        if ["발음", "ipa", "pronunc", "pitch"].contains(where: name.contains) { return (.pronunciation, false) }
        let japanese = ["jp", "japan", "日本", "일본"].contains(where: name.contains)
        return (.translations, japanese)
    }
}

/// The tour's answers and progress. Answers apply to Kkul's settings as they're given,
/// so quitting halfway keeps what was set.
@Observable
final class Tour {
    var step: TourStep = .welcome
    /// +1 going forward, -1 going back: the side the next step slides in from.
    var direction = 1
    var readsJapanese: Bool?
    #if PRIVATE_COURSE
    var grammarChoice: TourGrammarChoice?
    /// The last video of the private course watched; 9 means not started (videos 1–9 teach Hangul).
    var courseLesson = 9
    #endif
    /// Dictionaries found in the Yomichan folder, nil until looked.
    var found: [FoundDictionary]?
    var chosen: Set<URL> = []
    var isChoosing = false
    /// Bumped to shake the choices when Continue needs an answer first.
    var nudge = 0
    var isNudging = false
    /// The decks in Anki, once it's connected.
    var deckNames: [String] = []
    var newDeckName = ""
    var isAddingDeck = false
    /// Bumped when the drop should react (a bounce).
    var cheer = 0
    /// True while the drop's words are still typing; Return finishes them first.
    var isTyping = false
    var finishTyping = 0

    func reset() {
        step = .welcome
        direction = 1
        readsJapanese = nil
        #if PRIVATE_COURSE
        grammarChoice = nil
        courseLesson = 9
        #endif
        found = nil
        chosen = []
        isChoosing = false
        deckNames = []
        newDeckName = ""
        isAddingDeck = false
    }
}

extension AppModel {
    /// Help > Kkul Tour, and the first launch of a new install.
    func startTour() {
        tour.reset()
        showsTour = true
    }

    /// A new install: no dictionaries, no texts, and the tour never ran.
    var shouldStartTour: Bool {
        guard !Store.isOverridden, !hasSeenTour, library.dictionaries.isEmpty, library.jobs.isEmpty else { return false }
        return ((try? container.mainContext.fetchCount(FetchDescriptor<MiningSession>())) ?? 0) == 0
    }

    /// The What's New sheet after an update, for people who already use Kkul.
    func showWhatsNewIfNeeded() {
        guard !Store.isOverridden, !showsTour, whatsNewSeen < WhatsNew.edition else { return }
        showsWhatsNew = true
    }

    func tourNext() {
        let step = tour.step
        #if PRIVATE_COURSE
        if step == .grammar, tour.grammarChoice == nil {
            tour.nudge += 1
            tour.isNudging = true
            Task {
                try? await Task.sleep(for: .seconds(1.2))
                tour.isNudging = false
            }
            return
        }
        if step == .grammar { applyGrammarChoice() }
        #endif
        if step == .done { finishTour(then: .newText); return }
        go(to: TourStep(rawValue: step.rawValue + 1) ?? .done, direction: 1)
    }

    func tourBack() {
        guard let previous = TourStep(rawValue: tour.step.rawValue - 1) else { return }
        go(to: previous, direction: -1)
    }

    /// The quiet button beside Continue: Skip, Later, or the welcome's "I've used Kkul before".
    func tourSecondary() {
        switch tour.step {
        case .welcome: go(to: .japanese, direction: 1)
        case .done: finishTour(then: .sample)
        default: go(to: TourStep(rawValue: tour.step.rawValue + 1) ?? .done, direction: 1)
        }
    }

    func skipTour() { go(to: .done, direction: 1) }

    func go(to step: TourStep, direction: Int) {
        tour.direction = direction
        withAnimation(Motion.slide) { tour.step = step }
    }

    enum TourExit { case newText, sample }

    /// Ends the tour on the Mine page, with an empty editor or a short sample text.
    func finishTour(then exit: TourExit) {
        hasSeenTour = true
        whatsNewSeen = WhatsNew.edition
        showsTour = false
        page = .mine
        newText()
        if exit == .sample {
            draft = Self.sampleText
            if library.hasTranslations { findWords() }
        }
    }

    /// Original sentences for "Try a sample text": everyday words at three levels.
    static let sampleText = """
        오늘은 날씨가 너무 좋아서 친구랑 한강에 갔어요.
        편의점에서 라면을 사 먹었는데 정말 맛있었어요.
        바람을 쐬니까 기분이 훨씬 나아졌어요.
        """

    #if PRIVATE_COURSE
    /// Both courses, or only the official list; with both, everything up to the last
    /// video watched becomes Known.
    func applyGrammarChoice() {
        guard let choice = tour.grammarChoice else { return }
        showsCourse = choice == .both
        guard choice == .both, tour.courseLesson >= 10 else { return }
        let watched = GrammarCatalog.beginner.points.filter { $0.lesson <= tour.courseLesson }
        let new = watched.filter { grammarMark(for: $0)?.grammarStatus != .known }
        if !new.isEmpty { setGrammarStatus(.known, for: new) }
    }
    #endif

    /// Looks in the Yomichan folder once (macOS may ask to allow Documents the first time).
    func scanYomichanFolder() async {
        guard tour.found == nil else { return }
        if let preview = TourPreview.found { tour.found = preview; tour.chosen = Set(preview.map(\.url)); return }
        let folder = DictionaryLibrary.yomichanFolder
        let imported = Set(library.dictionaries.map(\.title))
        let found = await Self.listDictionaries(in: folder).filter { !imported.contains($0.title) }
        tour.found = found
        tour.chosen = Set(found.filter { tour.readsJapanese != false || !$0.guess.japanese }.map(\.url))
    }

    @concurrent
    nonisolated private static func listDictionaries(in folder: URL) async -> [FoundDictionary] {
        let zips = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension.lowercased() == "zip" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        return zips.compactMap { zip in DictionaryLibrary.title(of: zip).map { FoundDictionary(url: zip, title: $0) } }
    }

    /// Imports the dictionaries ticked in the tour.
    func importChosenDictionaries() {
        let files = (tour.found ?? []).filter { tour.chosen.contains($0.url) }.map(\.url)
        guard !files.isEmpty else { return }
        library.importFiles(files)
        tour.isChoosing = false
        tour.cheer += 1
    }

    /// True when a Korean–Japanese dictionary is imported, importing, or ticked to import.
    var hasJapaneseDictionary: Bool {
        library.dictionaries.contains { $0.language == "ja" && $0.isEnabled }
            || (tour.found ?? []).contains { $0.guess.japanese && tour.chosen.contains($0.url) && !library.jobs.isEmpty }
            || library.jobs.contains { $0.fileName.lowercased().contains("jp") }
    }

    /// The decks in Anki, for the deck step.
    func loadDeckNames() async {
        if let preview = TourPreview.decks { tour.deckNames = preview; return }
        guard anki.state.isConnected, let names = try? await anki.client.deckNames() else { return }
        tour.deckNames = names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

/// Snapshot runs only: sample answers so every step can be shown without a real Mac setup.
enum TourPreview {
    static var isOn: Bool { Snapshot.isRunning }
    static var found: [FoundDictionary]? {
        guard isOn else { return nil }
        return [("KRDICT 2024", "krdict.zip"), ("Korean Frequency", "freq.zip"), ("발음 IPA 2", "ipa.zip"), ("KRDICT JP 2024", "krdictjp.zip")]
            .map { FoundDictionary(url: URL(fileURLWithPath: "/tmp/kkul-preview/\($0.1)"), title: $0.0) }
    }
    static var decks: [String]? {
        isOn ? ["Default", "Japanese", "Japanese::Core 2k", "Korean", "Korean::Drama Sentences", "Korean::Vocab"] : nil
    }
}
