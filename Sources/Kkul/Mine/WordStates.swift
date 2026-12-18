import Foundation
import KkulKit
import SwiftData

/// Every word's status in memory (S-039), so coloring a text or a lookup never waits on the
/// database: your marks, what you've met, what Kkul added, and the words in your Anki deck.
/// Writes go to WordMark at once; `revision` changes with every change, for views and scores.
@Observable
final class WordStates {
    private var marks: [String: WordMarkKind] = [:]
    /// When each word was first met.
    private var seen: [String: Date] = [:]
    private var added: Set<String> = []
    /// Dictionary forms of the words in the Anki deck, from the last check.
    private(set) var deck: Set<String> = []
    /// Bumped on every change.
    private(set) var revision = 0
    @ObservationIgnored private let container: ModelContainer

    init(container: ModelContainer) {
        self.container = container
        load()
    }

    private var context: ModelContext { container.mainContext }

    /// Reads every WordMark once (launch, and after the backfill).
    func load() {
        let rows = (try? context.fetch(FetchDescriptor<WordMark>())) ?? []
        marks = [:]
        seen = [:]
        added = []
        for row in rows {
            if row.markKind != .none { marks[row.lemma] = row.markKind }
            if let seenAt = row.seenAt { seen[row.lemma] = seenAt }
            if row.addedAt != nil { added.insert(row.lemma) }
        }
        revision += 1
    }

    /// A word's status. With `before`, a word first met at or after that moment is still New:
    /// in a text, the words you meet there for the first time show as New, not Seen.
    func state(_ lemma: String, before: Date? = nil) -> WordKnowledge {
        let met = seen[lemma].map { first in before.map { first < $0 } ?? true } ?? false
        return WordKnowledge.resolve(mark: marks[lemma] ?? .none, inDeck: isInDeck(lemma), seen: met)
    }

    /// In the Anki deck now, or added by Kkul (so Learning holds while Anki is closed).
    func isInDeck(_ lemma: String) -> Bool { deck.contains(lemma) || added.contains(lemma) }

    /// Words you unticked: they start unticked in later texts.
    var ignored: Set<String> { Set(marks.filter { $0.value == .ignored }.keys) }

    /// Words that start unticked in a new text: Ignored, and Known (no card needed).
    var startsUnticked: Set<String> { Set(marks.keys) }

    func mark(of lemma: String) -> WordMarkKind { marks[lemma] ?? .none }

    // MARK: Changes

    /// Met in a mined text or a lookup.
    func markSeen(_ lemmas: some Sequence<String>) {
        let new = Set(lemmas).filter { seen[$0] == nil }
        guard !new.isEmpty else { return }
        let now = Date()
        for lemma in new {
            row(lemma).seenAt = now
            seen[lemma] = now
        }
        save()
    }

    /// Known, Ignored, or back to none.
    func setMark(_ mark: WordMarkKind, for lemmas: some Sequence<String>) {
        var changed = false
        for lemma in lemmas where (marks[lemma] ?? .none) != mark {
            let row = row(lemma)
            row.markKind = mark
            row.updatedAt = .now
            marks[lemma] = mark == .none ? nil : mark
            changed = true
        }
        if changed { save() }
    }

    /// Kkul added it to Anki: Learning from now on; a word you add isn't ignored anymore.
    func noteAdded(_ lemmas: some Sequence<String>) {
        let now = Date()
        for lemma in lemmas {
            let row = row(lemma)
            row.addedAt = now
            if row.seenAt == nil { row.seenAt = now; seen[lemma] = now }
            if row.markKind == .ignored { row.markKind = .none; marks[lemma] = nil }
            added.insert(lemma)
            deck.insert(lemma)
        }
        save()
    }

    /// Removed from Anki: back to Seen (unless the deck still has it some other way).
    func noteRemoved(_ lemmas: some Sequence<String>) {
        for lemma in lemmas {
            row(lemma).addedAt = nil
            added.remove(lemma)
            deck.remove(lemma)
        }
        save()
    }

    /// Asks Anki which words the deck has, then turns them into dictionary forms off the main
    /// thread. Keeps the last set when Anki can't be asked.
    @discardableResult
    func refreshDeck(anki: AnkiConnect, deck name: String, dictionaries: URL, kiwi: KiwiAnalyzer?) async -> Bool {
        guard let raw = try? await anki.deckWords(inDeck: name) else { return false }
        let lemmas = await Self.lemmas(raw, dictionaries: dictionaries, kiwi: kiwi)
        deck = lemmas
        revision += 1
        return true
    }

    /// Replaces the deck set (snapshots and the self-test).
    func setDeck(_ lemmas: Set<String>) {
        deck = lemmas
        revision += 1
    }

    @concurrent
    nonisolated private static func lemmas(_ raw: Set<String>, dictionaries: URL, kiwi: KiwiAnalyzer?) async -> Set<String> {
        guard let store = try? DictionaryStore(url: dictionaries) else { return raw }
        return (try? WordFinder(store: store, kiwi: kiwi).deckLemmas(raw)) ?? raw
    }

    // MARK: Rows

    private func row(_ lemma: String) -> WordMark {
        if let existing = try? context.fetch(FetchDescriptor<WordMark>(predicate: #Predicate { $0.lemma == lemma })).first {
            return existing
        }
        let row = WordMark(lemma: lemma)
        context.insert(row)
        return row
    }

    private func save() {
        try? context.save()
        revision += 1
    }
}
