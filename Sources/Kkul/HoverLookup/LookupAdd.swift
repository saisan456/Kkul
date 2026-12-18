import Foundation
import KkulKit
import SwiftData

/// Add to Anki from the hover popup (S-036): the word goes in like a mined word, with its
/// sentence, picture and audio, into the same decks. It's kept in a "looked up" text for the
/// day, so it shows in Recent Texts and the study log counts it.
extension AppModel {
    /// Adds one looked-up word. Returns what went wrong, or nil when it's in Anki.
    func addLookedUpWord(_ found: FoundWord, sentence: String) async -> String? {
        var connected = anki.state.isConnected
        if !connected { connected = await anki.check().isConnected }
        guard connected else { return "Open Anki to add cards." }
        let context = container.mainContext
        let session = lookupSession(adding: sentence)
        let word = Word(korean: found.korean)
        word.form = found.form
        word.sentence = sentence
        word.translation = found.senses.joined(separator: "\n")
        word.shortTranslation = ShortTranslation.make(from: found.senses)
        word.japanese = found.japanese.joined(separator: "、")
        word.partOfSpeech = found.partOfSpeech
        word.pronunciation = found.pronunciation ?? ""
        word.alternatives = found.alternatives.joined(separator: ", ")
        word.frequencyRank = found.frequencyRank ?? 0
        word.wordLevel = WordLevel(dictionaryLevel: found.dictionaryLevel, frequencyRank: found.frequencyRank)
        word.order = session.words.count
        word.session = session
        context.insert(word)

        var picture: URL?
        if addsPictures, let finder = pictureFinder, let query = PictureFinder.query(for: word.shortTranslation),
           let url = try? await finder.find(query) {
            word.pictureURL = url.absoluteString
            picture = await PictureStore.shared.localFile(for: word, finder: finder)
        }
        let base = anki.kkulDeck, split = anki.splitsByLevel
        var maker = CardMaker(anki: anki.client) { split ? AnkiLink.join([base, $0.deckName]) : base }
        maker.audio = addsAudio ? SpeechAudio(voice: voice) : nil
        let draft = CardDraft(id: word.uid, korean: word.korean, senses: word.senses, shortTranslation: word.shortTranslation,
                              sentence: word.sentence, form: word.form, pronunciation: word.pronunciation,
                              japanese: addsJapanese ? found.japanese : [], level: word.wordLevel, picture: picture)
        do {
            let results = try await maker.add([draft], isCancelled: { false }) { _, _ in }
            switch results[word.uid]?.result {
            case .success(let id):
                word.wordStatus = .added
                word.ankiNoteID = id
                logAdded([word])
                words.noteAdded([word.korean])
                try? context.save()
                return nil
            case .failure(let error):
                word.wordStatus = .failed
                word.errorMessage = error.localizedDescription
                try? context.save()
                return error.localizedDescription
            case nil:
                return "Anki didn't answer."
            }
        } catch {
            return error.localizedDescription
        }
    }

    /// Today's text for looked-up words, with each new sentence added to it.
    private func lookupSession(adding sentence: String) -> MiningSession {
        let context = container.mainContext
        let today = Calendar.current.startOfDay(for: .now)
        let existing = (try? context.fetch(FetchDescriptor<MiningSession>(predicate: #Predicate { $0.isLookups && $0.createdAt >= today })))?.first
        let session = existing ?? {
            let session = MiningSession(text: "")
            session.isLookups = true
            context.insert(session)
            return session
        }()
        let lines = session.text.components(separatedBy: "\n")
        if !sentence.isEmpty, !lines.contains(sentence) {
            session.text = session.text.isEmpty ? sentence : session.text + "\n" + sentence
        }
        return session
    }
}
