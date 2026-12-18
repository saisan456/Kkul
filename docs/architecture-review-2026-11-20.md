# Architecture review, 2026-11-20 (end of M1)

4,200 lines of Swift. No file is over 400 lines. KkulKit holds the logic
(Hangul, deinflection, dictionaries, AnkiConnect, note type); the app target
holds SwiftUI, SwiftData, and the glue. The churn sits in the test hooks
(SelfTest, Snapshot, SeedData) and in Models.swift, which is expected while
stories are added.

## Card making moves into KkulKit  [Strong]

Files: Sources/Kkul/Mine/AddToAnki.swift (130 lines), Sources/KkulKit/NoteType.swift
Signal: before a big feature (M2 adds audio and pictures to every note); pure logic inside a `@MainActor` model.
Problem: the add loop (set up the note type and decks, build fields, batch, cancel, map results) lives in
`AppModel.addToAnki`, where unit tests can't reach it. M2 adds two more steps per note (make audio, find a
picture), each with its own failures; on the main actor this would grow into a 250-line method that only the
self-test can check.
Proposal: a deep `CardMaker` in KkulKit that takes plain values and returns results per word.

```swift
public struct CardDraft: Sendable { public let id: UUID; public let korean: String; /* senses, short translation, sentence, form, pronunciation, Japanese, level */ }
public struct CardMaker: Sendable {
    public init(anki: AnkiConnect, deck: @escaping @Sendable (WordLevel) -> String)
    public func add(_ drafts: [CardDraft], isCancelled: @Sendable () -> Bool,
                    progress: @Sendable (Int, Int) -> Void) async throws -> [UUID: Result<Int, AnkiConnect.Failure>]
}
```

Benefits: locality (all of "a word becomes a note" in one file); M2's audio and picture steps become seams
on CardMaker with a test adapter; unit tests run the whole add against FakeAnki in milliseconds.
Proof of same behavior: the 15 Anki self-test checks (decks, tags, fields, failures, skips) and the NoteType
unit tests pass unchanged.
Plan: 1) add CardMaker + tests; 2) move AppModel.addToAnki onto it. One commit.

## Word rows get their own file  [Worth exploring]

Files: Sources/Kkul/Mine/WordList.swift (356 lines)
Signal: approaching the 400-line type limit; M2 adds a play button and a thumbnail to each row.
Proposal: move WordRow, StatusMark, ShortTranslationCell into Mine/WordRow.swift when M2 touches them.

## AppModel holds the Mine page's state  [Speculative]

Files: Sources/Kkul/Models.swift
Signal: none yet. Draft, finding, adding, editing, and inspector flags sit on AppModel (12 properties). Split
into a `MineModel` if Sessions (S-014) needs its own copy of this state.

## Top recommendation

Card making moves into KkulKit, done now as the first step of M2.

## Considered, not recommended

- A protocol around DictionaryStore: it has one adapter (SQLite) and tests already use real temporary stores.
- Merging SeedData and Snapshot states: they change for different reasons.
