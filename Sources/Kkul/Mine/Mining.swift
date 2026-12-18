import Foundation
import KkulKit
import SwiftData

/// Find Words: reads the draft off the main thread and saves a session.
extension AppModel {
    func findWords() {
        guard canFindWords else { return }
        guard library.hasTranslations else {
            findError = "Import a dictionary with translations first, on the Dictionaries page."
            return
        }
        let text = draft
        let storeURL = library.url
        let kiwi = reader.analyzerForUse()
        isFinding = true
        findError = nil
        Task {
            let result = await Self.find(text, storeURL: storeURL, kiwi: kiwi)
            isFinding = false
            switch result {
            case .success(let found):
                saveSession(text: text, found: found)
                await checkAnki()
                await findPictures()
            case .failure(let error):
                findError = "Unable to find words. \(error.localizedDescription)"
            }
        }
    }

    /// Check Anki Again (⌘R): looks for Anki, then finishes a check that couldn't run.
    /// Starts Anki hidden in the background, then refreshes Review and finishes a check that couldn't run.
    func openAnkiInBackground() async {
        guard await anki.openAnkiInBackground() else {
            await review.refresh()
            return
        }
        await review.refresh()
        if currentSession?.words.contains(where: { $0.wordStatus == .notChecked }) == true { await checkAnki() }
    }

    func retryAnki() {
        Task {
            if await anki.check().isConnected,
               currentSession?.words.contains(where: { $0.wordStatus == .notChecked }) == true {
                await checkAnki()
            }
        }
    }

    /// S-005: hides words already anywhere in the parent deck. Without Anki, words show "Not checked".
    func checkAnki() async {
        guard let session = currentSession else { return }
        let words = session.words.filter { [.new, .notChecked, .alreadyInAnki].contains($0.wordStatus) }
        guard !words.isEmpty else { return }
        isCheckingAnki = true
        defer { isCheckingAnki = false }
        // The deck's words, as dictionary forms, also decide which words show as Learning (S-039).
        if await self.words.refreshDeck(anki: anki.client, deck: anki.parentDeck, dictionaries: library.url, kiwi: reader.analyzer) {
            for word in words { word.wordStatus = self.words.isInDeck(word.korean) ? .alreadyInAnki : .new }
        } else {
            for word in words where word.wordStatus != .alreadyInAnki { word.wordStatus = .notChecked }
            await anki.check()
        }
        try? container.mainContext.save()
    }

    @concurrent
    nonisolated private static func find(_ text: String, storeURL: URL, kiwi: KiwiAnalyzer?) async -> Result<FindResult, Error> {
        do {
            return .success(try WordFinder(store: DictionaryStore(url: storeURL), kiwi: kiwi).find(in: text))
        } catch {
            return .failure(error)
        }
    }

    private func saveSession(text: String, found: FindResult) {
        let context = container.mainContext
        let session = MiningSession(text: text)
        session.notInDictionaryText = found.notInDictionary.joined(separator: "\n")
        session.reading = found.reading
        context.insert(session)
        let skipped = words.startsUnticked
        for (index, item) in found.words.enumerated() {
            let word = Word(korean: item.korean)
            word.form = item.form
            word.sentence = item.sentence
            word.translation = item.senses.joined(separator: "\n")
            word.shortTranslation = ShortTranslation.make(from: item.senses)
            word.japanese = item.japanese.joined(separator: "、")
            word.partOfSpeech = item.partOfSpeech
            word.pronunciation = item.pronunciation ?? ""
            word.alternatives = item.alternatives.joined(separator: ", ")
            word.frequencyRank = item.frequencyRank ?? 0
            word.count = item.count
            word.wordLevel = WordLevel(dictionaryLevel: item.dictionaryLevel, frequencyRank: item.frequencyRank)
            word.order = index
            word.isTicked = !skipped.contains(item.korean)
            word.session = session
            context.insert(word)
        }
        logMined(session)
        try? context.save()
        words.markSeen(found.words.map(\.korean))
        revealSessionID = session.uid
        currentSessionID = session.uid
        selection = nil
        addSummary = nil
    }

    /// Text from outside (Services): put it in the editor and find its words at once.
    func mine(_ text: String) {
        newText()
        page = .mine
        draft = KoreanText.normalizeLines(text)
        findWords()
    }

    /// Texts mined before readings existed get one in the background when they open (S-039).
    func ensureReading(_ session: MiningSession) async {
        guard session.reading == nil, !session.isLookups, !session.text.isEmpty else { return }
        let text = session.text
        if case .success(let found) = await Self.find(text, storeURL: library.url, kiwi: reader.analyzer) {
            session.reading = found.reading
            try? container.mainContext.save()
        }
    }

    /// Shows a past session on the Mine page.
    func open(_ session: MiningSession) {
        currentSessionID = session.uid
        selection = nil
        addSummary = nil
        pictureProblem = nil
        page = .mine
    }

    /// Deletes a session and its word list. Anki is never touched.
    func deleteSession(_ session: MiningSession) {
        if currentSessionID == session.uid { currentSessionID = nil }
        container.mainContext.delete(session)
        try? container.mainContext.save()
    }

    /// Back to the editor with the session's text.
    func editText() {
        if let session = currentSession { draft = session.text }
        currentSessionID = nil
    }

    /// Clears the editor for a new text.
    func newText() {
        sourcePicture = nil
        addSummary = nil
        draft = ""
        currentSessionID = nil
        findError = nil
    }
}
