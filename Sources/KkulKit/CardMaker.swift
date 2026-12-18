import Foundation

/// One word on its way to Anki, as plain values.
public struct CardDraft: Sendable {
    public let id: UUID
    public let korean: String
    public let senses: [String]
    public let shortTranslation: String
    public let sentence: String
    public let form: String
    public let pronunciation: String
    public let japanese: [String]
    public let level: WordLevel
    /// A picture to download into Anki, or nil for none.
    public let picture: URL?

    public init(id: UUID, korean: String, senses: [String], shortTranslation: String, sentence: String, form: String,
                pronunciation: String, japanese: [String], level: WordLevel, picture: URL? = nil) {
        self.picture = picture
        self.id = id
        self.korean = korean
        self.senses = senses
        self.shortTranslation = shortTranslation
        self.sentence = sentence
        self.form = form
        self.pronunciation = pronunciation
        self.japanese = japanese
        self.level = level
    }
}

/// Turns words into Kkul notes in Anki: sets up the note type and level decks, then adds
/// the notes in batches so the caller can show progress and cancel between batches.
public struct CardMaker: Sendable {
    public let anki: AnkiConnect
    public let deck: @Sendable (WordLevel) -> String
    public var batchSize = 10
    /// Makes each word's audio. Nil adds notes without audio.
    public var audio: SpeechAudio?

    /// What happened to one word.
    public struct Outcome: Sendable, Equatable {
        public let result: Result<Int, AnkiConnect.Failure>
        /// Media that couldn't be added; the note was added without it.
        public var warnings: [String] = []
    }

    public init(anki: AnkiConnect, deck: @escaping @Sendable (WordLevel) -> String) {
        self.anki = anki
        self.deck = deck
    }

    public enum SetupError: LocalizedError {
        case failed(String)
        public var errorDescription: String? {
            if case .failed(let reason) = self { "Unable to set up Kkul's decks in Anki. \(reason)" } else { nil }
        }
    }

    /// Adds the drafts and returns, per draft id, the new note id or why it failed.
    /// Drafts after a cancel are left out of the result. Throws SetupError when the note type or decks can't be made.
    public func add(_ drafts: [CardDraft], isCancelled: @Sendable () -> Bool = { false },
                    progress: @Sendable (_ done: Int, _ total: Int) -> Void = { _, _ in }) async throws -> [UUID: Outcome] {
        do {
            try await NoteType.ensure(in: anki, decks: WordLevel.allCases.map(deck))
        } catch {
            throw SetupError.failed(error.localizedDescription)
        }
        var results: [UUID: Outcome] = [:]
        for start in stride(from: 0, to: drafts.count, by: batchSize) {
            if isCancelled() { break }
            let batch = Array(drafts[start..<min(start + batchSize, drafts.count)])
            var media: [UUID: (audio: String, picture: String, warnings: [String])] = [:]
            for draft in batch { media[draft.id] = await storeMedia(for: draft) }
            do {
                let added = try await anki.addNotes(batch.map { note($0, audio: media[$0.id]?.audio ?? "", picture: media[$0.id]?.picture ?? "") })
                for (draft, result) in zip(batch, added) {
                    results[draft.id] = Outcome(result: result, warnings: media[draft.id]?.warnings ?? [])
                }
            } catch {
                let failure = (error as? AnkiConnect.Failure) ?? .anki(error.localizedDescription)
                for draft in batch { results[draft.id] = Outcome(result: .failure(failure)) }
            }
            progress(min(start + batch.count, drafts.count), drafts.count)
        }
        return results
    }

    /// Puts the word's audio and picture into Anki's media folder. Returns the field values,
    /// empty for media that couldn't be made, with a warning saying why.
    func storeMedia(for draft: CardDraft) async -> (audio: String, picture: String, warnings: [String]) {
        var audioField = "", pictureField = "", warnings: [String] = []
        if let audio {
            do {
                let data = try audio.make(draft.korean)
                let name = try await anki.storeMediaFile(name: audio.fileName(for: draft.korean), data: data)
                audioField = "[sound:\(name)]"
            } catch {
                warnings.append("No audio: \(error.localizedDescription)")
            }
        }
        if let picture = draft.picture {
            do {
                let ext = ["jpg", "jpeg", "png", "gif", "webp"].contains(picture.pathExtension.lowercased()) ? picture.pathExtension.lowercased() : "jpg"
                let fileName = "kkul_\(SpeechAudio.hash(picture.absoluteString)).\(ext)"
                // A picture kept on this Mac goes in as bytes; Anki can't read Kkul's files.
                let name = picture.isFileURL
                    ? try await anki.storeMediaFile(name: fileName, data: try Data(contentsOf: picture))
                    : try await anki.storeMediaFile(name: fileName, downloadFrom: picture)
                pictureField = "<img src=\"\(name)\">"
            } catch {
                warnings.append("No picture: \(error.localizedDescription)")
            }
        }
        return (audioField, pictureField, warnings)
    }

    func note(_ draft: CardDraft, audio: String = "", picture: String = "") -> AnkiConnect.NewNote {
        AnkiConnect.NewNote(
            deck: deck(draft.level), model: NoteType.name,
            fields: NoteType.fields(korean: draft.korean, senses: draft.senses, shortTranslation: draft.shortTranslation,
                                    sentence: draft.sentence, form: draft.form, pronunciation: draft.pronunciation,
                                    level: draft.level, japanese: draft.japanese, audio: audio, picture: picture),
            tags: NoteType.tags(for: draft.level))
    }
}
