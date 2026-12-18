import Foundation
import Testing
@testable import KkulKit

struct AnkiConnectTests {
    @Test func connected() async {
        let fake = FakeAnki()
        #expect(await fake.client().status() == .connected(version: 6))
    }

    @Test func ankiNotOpen() async {
        let fake = FakeAnki()
        fake.isRunning = false
        #expect(await fake.client().status() == .ankiNotOpen)
    }

    @Test func oldAddOn() async {
        let fake = FakeAnki()
        fake.version = 5
        #expect(await fake.client().status() == .addOnMissing)
    }

    @Test func somethingElseOnThePort() async {
        // A real server on a closed port: nothing answers.
        let anki = AnkiConnect(url: URL(string: "http://127.0.0.1:1")!)
        #expect(await anki.status() == .ankiNotOpen)
    }

    @Test func deckWordsReadWordFieldsOnly() async throws {
        let fake = FakeAnki()
        fake.addNote(deck: "Korean::Vocab", fields: ["Front": "<b>먹다</b>[sound:meokda.mp3]", "Back": "to eat"])
        fake.addNote(deck: "Korean", fields: ["Front": "학교&nbsp;", "Back": "school 학교에서 공부해요"])
        fake.addModel("Korean Sentences", fields: ["Sentence", "Hangul"])
        fake.addNote(deck: "Korean", model: "Korean Sentences", fields: ["Sentence": "밥을 먹어요", "Hangul": "가다"])
        fake.addNote(deck: "Japanese", fields: ["Front": "친구", "Back": "friend"])
        fake.addNote(deck: "Korean2", fields: ["Front": "바다", "Back": "sea"])
        let known = try await fake.client().deckWords(inDeck: "Korean")
        // Sentence is the first field, so its words (밥을, 먹어요) count too; Back never does.
        #expect(known == ["먹다", "학교", "가다", "밥을", "먹어요"])
    }

    @Test func quoting() {
        #expect(AnkiConnect.quoted("Korean::Kkul") == #""Korean\:\:Kkul""#)
        #expect(AnkiConnect.quoted("a\"b*") == #""a\"b\*""#)
    }

    @Test func addNotesReportsEachResult() async throws {
        let fake = FakeAnki()
        let anki = fake.client()
        try await anki.createDeck("Korean::Kkul::1 Beginner")
        fake.failWords = ["실패"]
        let notes = ["먹다", "실패", "먹다"].map {
            AnkiConnect.NewNote(deck: "Korean::Kkul::1 Beginner", model: "Basic", fields: ["Front": $0, "Back": "x"], tags: ["kkul"])
        }
        let results = try await anki.addNotes(notes)
        #expect(results.count == 3)
        #expect((try? results[0].get()) != nil)
        #expect(results[1] == .failure(.anki("cannot create note for unknown reason")))
        #expect(results[2] == .failure(.anki("cannot create note because it is a duplicate")))
        #expect(fake.notes.count == 1)
    }
}
