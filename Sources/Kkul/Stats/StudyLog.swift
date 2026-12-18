import Foundation
import KkulKit
import SwiftData

/// The study log behind the Stats page (S-033): what you mined, added and learned, and when.
/// Find Words, Add to Anki, Remove from Anki and grammar marks write to it. It never reads Anki.
extension AppModel {
    /// A text was mined.
    func logMined(_ session: MiningSession) {
        let event = StudyEvent(kind: .mined, date: session.createdAt, ref: session.uid.uuidString)
        event.amount = session.text.count
        container.mainContext.insert(event)
    }

    /// Words went into Anki.
    func logAdded(_ words: [Word], at date: Date = .now) {
        for word in words {
            container.mainContext.insert(Self.addedEvent(word, date: date))
        }
    }

    /// Remove from Anki undoes the add: it leaves no trace in the stats.
    func unlogAdded(_ words: [Word]) {
        let refs = Set(words.map(\.uid.uuidString))
        let added = StudyKind.added.rawValue
        let events = (try? container.mainContext.fetch(FetchDescriptor<StudyEvent>(
            predicate: #Predicate { $0.kind == added }))) ?? []
        for event in events where refs.contains(event.ref) {
            container.mainContext.delete(event)
        }
    }

    /// Grammar points were marked. Learning and Known count as studying that day; going back
    /// to New takes back that day's marks, so a slip of ⌘3 doesn't light up the grid.
    func logGrammar(_ status: GrammarStatus, markIDs: [String]) {
        let context = container.mainContext
        if status == .new {
            let grammar = StudyKind.grammar.rawValue
            let today = Calendar.current.startOfDay(for: .now)
            let events = (try? context.fetch(FetchDescriptor<StudyEvent>(
                predicate: #Predicate { $0.kind == grammar && $0.date >= today }))) ?? []
            let ids = Set(markIDs)
            for event in events where ids.contains(event.ref) { context.delete(event) }
        } else {
            for id in Set(markIDs) {
                context.insert(StudyEvent(kind: .grammar, ref: id, subject: id))
            }
        }
    }

    /// The first time the log is empty but there is history, rebuild it from what the store
    /// already has: words in Anki dated by their note id, texts by when they were mined,
    /// grammar marks by when they were last changed.
    func backfillStudyLogIfNeeded() {
        let context = container.mainContext
        guard ((try? context.fetchCount(FetchDescriptor<StudyEvent>())) ?? 0) == 0 else { return }
        let sessions = (try? context.fetch(FetchDescriptor<MiningSession>())) ?? []
        let marks = (try? context.fetch(FetchDescriptor<GrammarMark>())) ?? []
        guard !sessions.isEmpty || !marks.isEmpty else { return }
        for session in sessions {
            // Looked-up words were never mined as a text.
            if !session.isLookups { logMined(session) }
            for word in session.words where word.wordStatus == .added {
                let date = StudyStats.date(fromAnkiNoteID: word.ankiNoteID) ?? word.createdAt
                context.insert(Self.addedEvent(word, date: date))
            }
        }
        for mark in marks where mark.grammarStatus != .new {
            context.insert(StudyEvent(kind: .grammar, date: mark.updatedAt, ref: mark.pointID, subject: mark.pointID))
        }
        try? context.save()
    }

    /// The first time word statuses exist (S-039), fill them from what the store already has:
    /// words in mined texts → Seen, words Kkul added → added (Learning), unticked words → Ignored.
    func backfillWordMarksIfNeeded() {
        let context = container.mainContext
        guard ((try? context.fetchCount(FetchDescriptor<WordMark>())) ?? 0) == 0 else { return }
        let sessions = ((try? context.fetch(FetchDescriptor<MiningSession>())) ?? []).filter { !$0.isLookups }
        let skipped = (try? context.fetch(FetchDescriptor<SkippedWord>())) ?? []
        let added = ((try? context.fetch(FetchDescriptor<StudyEvent>())) ?? []).filter { $0.kind == StudyKind.added.rawValue }
        guard !sessions.isEmpty || !skipped.isEmpty || !added.isEmpty else { return }
        var rows: [String: WordMark] = [:]
        func row(_ lemma: String) -> WordMark {
            if let existing = rows[lemma] { return existing }
            let new = WordMark(lemma: lemma)
            rows[lemma] = new
            context.insert(new)
            return new
        }
        for session in sessions {
            for word in session.words {
                let mark = row(word.korean)
                if mark.seenAt.map({ $0 > session.createdAt }) ?? true { mark.seenAt = session.createdAt }
                if word.wordStatus == .added {
                    mark.addedAt = StudyStats.date(fromAnkiNoteID: word.ankiNoteID) ?? word.createdAt
                }
            }
        }
        for event in added where !event.subject.isEmpty {
            let mark = row(event.subject)
            if mark.addedAt == nil { mark.addedAt = event.date }
            if mark.seenAt == nil { mark.seenAt = event.date }
        }
        for word in skipped where !word.korean.isEmpty {
            row(word.korean).markKind = .ignored
        }
        try? context.save()
        words.load()
    }

    private static func addedEvent(_ word: Word, date: Date) -> StudyEvent {
        let event = StudyEvent(kind: .added, date: date, ref: word.uid.uuidString, subject: word.korean)
        event.level = word.level
        event.frequencyRank = word.frequencyRank
        return event
    }
}
