import Foundation
import KkulKit
import SwiftData

/// Add to Anki (S-007) and remembered skips (S-008).
extension AppModel {
    /// Ticked words that can go to Anki now.
    var wordsToAdd: [Word] {
        (currentSession?.words ?? []).filter(Self.canAdd).sorted { $0.order < $1.order }
    }

    private static func canAdd(_ word: Word) -> Bool {
        word.isTicked && (word.wordStatus == .new || word.wordStatus == .failed)
    }

    /// Why Add to Anki is disabled, or nil when it isn't.
    var addBlocker: String? {
        if isAdding { return "Adding words…" }
        if !anki.state.isConnected { return "Open Anki to check for words you already have." }
        if currentSession?.words.contains(where: { $0.wordStatus == .notChecked }) == true { return "Check Again to hide words you already have." }
        if currentSession?.words.contains(where: Self.canAdd) != true { return "Tick the words you want to add." }
        return nil
    }

    func addToAnki() {
        guard addBlocker == nil, let session = currentSession else { return }
        let words = wordsToAdd
        isAdding = true
        addProgress = (0, words.count)
        addSummary = nil
        justAdded = [:]
        dripTrigger += 1
        let finder = pictureFinder
        let withPictures = addsPictures
        let base = anki.kkulDeck, split = anki.splitsByLevel
        let withJapanese = addsJapanese
        var maker = CardMaker(anki: anki.client) { split ? AnkiLink.join([base, $0.deckName]) : base }
        maker.audio = addsAudio ? SpeechAudio(voice: voice) : nil
        let cancel = CancelFlag()
        cancelAddingFlag = cancel
        Task {
            defer { isAdding = false }
            // The picture kept on this Mac: Pixabay's own link may have expired.
            var drafts: [CardDraft] = []
            for word in words {
                let picture = withPictures && !word.pictureRemoved
                    ? await PictureStore.shared.localFile(for: word, finder: finder) : nil
                drafts.append(CardDraft(id: word.uid, korean: word.korean, senses: word.senses, shortTranslation: word.shortTranslation,
                                        sentence: word.sentence, form: word.form, pronunciation: word.pronunciation,
                                        japanese: word.japanese.isEmpty || !withJapanese ? [] : word.japanese.components(separatedBy: "、"), level: word.wordLevel,
                                        picture: picture))
            }
            let results: [UUID: CardMaker.Outcome]
            do {
                results = try await maker.add(drafts, isCancelled: { cancel.isSet }) { done, total in
                    Task { @MainActor in self.addProgress = (done, total) }
                }
            } catch {
                addSummary = error.localizedDescription
                return
            }
            var added = 0
            var warnings: [String] = []
            for word in words {
                warnings += results[word.uid]?.warnings ?? []
                switch results[word.uid]?.result {
                case .success(let id):
                    word.wordStatus = .added
                    word.ankiNoteID = id
                    word.errorMessage = ""
                    logAdded([word])
                    self.words.noteAdded([word.korean])
                    added += 1
                case .failure(let error):
                    word.wordStatus = .failed
                    word.errorMessage = error.localizedDescription
                case nil:
                    break // cancelled before this word
                }
            }
            try? container.mainContext.save()
            if added > 0 { celebrateAdd(words.filter { $0.wordStatus == .added }) }
            let failed = session.words.filter { $0.wordStatus == .failed }.count
            let deck = base
            addSummary = failed == 0
                ? "Added \(added) \(added == 1 ? "word" : "words") to \(deck)."
                : "Added \(added) \(added == 1 ? "word" : "words"). \(failed) couldn't be added."
            // Media problems repeat per word; say each kind once.
            for warning in Set(warnings).sorted() { addSummary! += " \(warning)" }
        }
    }

    /// The reward after an add: checks land in a wave and the mascot cheers.
    /// Never blocks input; the next text can be pasted at once.
    private func celebrateAdd(_ added: [Word]) {
        lastAddedCount = added.count
        justAdded = Dictionary(uniqueKeysWithValues: added.enumerated().map { ($1.uid, $0) })
        addCelebration += 1
        let celebration = addCelebration
        Task {
            try? await Task.sleep(for: .seconds(Motion.Beat.linger))
            if addCelebration == celebration { justAdded = [:] }
        }
    }

    // MARK: Remove from Anki (undo Add to Anki)

    /// Words in this session that Kkul added to Anki and can take back out.
    var wordsToRemove: [Word] {
        (currentSession?.sortedWords ?? []).filter { $0.wordStatus == .added && $0.ankiNoteID > 0 }
    }

    /// Why Remove from Anki is disabled, or nil when it isn't.
    var removeBlocker: String? {
        if isAdding || isRemoving { return isRemoving ? "Removing words…" : "Adding words…" }
        if !anki.state.isConnected { return "Open Anki to remove cards." }
        if wordsToRemove.isEmpty { return "No cards from this text to remove." }
        return nil
    }

    /// Deletes the notes Kkul added for this session's words, and makes the
    /// words addable again (still ticked). Ask first: Anki can't undo it.
    func removeFromAnki() {
        guard removeBlocker == nil else { return }
        let words = wordsToRemove
        let client = anki.client
        isRemoving = true
        addSummary = nil
        Task {
            defer { isRemoving = false }
            do {
                try await client.deleteNotes(words.map(\.ankiNoteID))
            } catch {
                addSummary = "Unable to remove the cards. \(error.localizedDescription)"
                return
            }
            unlogAdded(words)
            self.words.noteRemoved(words.map(\.korean))
            for word in words {
                word.wordStatus = .new
                word.ankiNoteID = 0
                word.errorMessage = ""
            }
            try? container.mainContext.save()
            addSummary = "Removed \(words.count) \(words.count == 1 ? "word" : "words") from Anki."
        }
    }

    func showInAnki() {
        Task { try? await anki.client.browse("tag:kkul added:1") }
    }

    // MARK: Skipped words (S-008)

    /// Ticks or unticks a word. An unticked word is Ignored (S-039): no color, not counted, and it
    /// starts unticked in later texts. Ticking it again takes the Ignore back.
    func setTicked(_ ticked: Bool, _ word: Word) {
        word.isTicked = ticked
        try? container.mainContext.save()
        if !ticked {
            words.setMark(.ignored, for: [word.korean])
        } else if words.mark(of: word.korean) == .ignored {
            words.setMark(.none, for: [word.korean])
        }
    }

    /// Ignored words (unticked once): they start unticked in later texts.
    func skippedWords() -> Set<String> { words.ignored }

    // MARK: Word status (S-039)

    /// A word's status in its text: words first met in this text show as New.
    func state(of word: Word) -> WordKnowledge {
        words.state(word.korean, before: word.session?.createdAt)
    }

    /// The word selected in Mine's list.
    var selectedWord: Word? {
        guard let selection else { return nil }
        return currentSession?.words.first { $0.uid == selection }
    }

    /// Marks a word Known, or takes Known back. A Known word needs no card, so it's unticked
    /// (without ignoring it) and starts unticked in later texts.
    func toggleKnown(_ word: Word) {
        let known = words.mark(of: word.korean) == .known
        words.setMark(known ? .none : .known, for: [word.korean])
        if !known, word.wordStatus != .added, word.isTicked {
            word.isTicked = false
            try? container.mainContext.save()
        }
    }

    /// Ignores a word (unticks it), or takes the Ignore back (ticks it).
    func toggleIgnored(_ word: Word) {
        guard word.wordStatus != .added else { return }
        setTicked(words.mark(of: word.korean) == .ignored, word)
    }

    /// Ticks or unticks every word in a level that can still be added.
    func setTicked(_ ticked: Bool, level: WordLevel) {
        for word in currentSession?.words ?? [] where word.wordLevel == level && word.wordStatus != .added && word.wordStatus != .alreadyInAnki {
            setTicked(ticked, word)
        }
    }
}

/// Cancel for an add that runs off the main actor; read between batches.
nonisolated final class CancelFlag: @unchecked Sendable { // @unchecked: guarded by lock
    private let lock = NSLock()
    private var value = false
    var isSet: Bool { lock.withLock { value } }
    func set() { lock.withLock { value = true } }
}

extension AppModel {
    /// Moves a word to another level, so its card goes into that level's deck (S-012).
    func setLevel(_ level: WordLevel, _ word: Word) {
        guard word.wordStatus != .added else { return }
        word.wordLevel = level
        try? container.mainContext.save()
    }
}
