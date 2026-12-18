import Foundation
import Testing
@testable import KkulKit

struct AnkiReviewTests {
    private func fakeWithWords() -> FakeAnki {
        let fake = FakeAnki()
        fake.addNote(deck: "Korean::Kkul::1 Beginner", fields: ["Front": "사과[sound:sagwa.mp3]", "Back": "apple"])
        fake.addNote(deck: "Korean::Kkul::2 Intermediate", fields: ["Front": "학교", "Back": "school"])
        fake.addNote(deck: "Korean::Vocab", fields: ["Front": "고양이", "Back": "cat"])
        return fake
    }

    @Test func countsIncludeSubdecks() async throws {
        let review = fakeWithWords().reviewClient()
        #expect(try await review.counts(deck: "Korean::Kkul") == .init(new: 2, learning: 0, review: 0))
        #expect(try await review.counts(deck: "Korean").due == 3)
    }

    @Test func studyLoopAnswersInAnkisOrder() async throws {
        let fake = fakeWithWords()
        let review = fake.reviewClient()
        try await review.select(deck: "Korean::Kkul")
        var queue = try await review.queue()
        #expect(queue.counts.due == 2)
        let first = try #require(queue.cards.first).cardId
        let rendered = try await review.render(card: first)
        #expect(rendered.questionHtml.contains("사과"))

        var prediction = try await review.predict(card: first)
        #expect(prediction.answers.map(\.rating) == [.again, .hard, .good, .easy])
        #expect(prediction.answers.last?.interval == "4d")
        try await review.answer(card: first, rating: .again, token: prediction.stateToken, elapsedMs: 4_000)

        // Again keeps the card in learning, and learning comes first.
        queue = try await review.queue()
        #expect(queue.counts == .init(new: 1, learning: 1, review: 0))
        #expect(queue.cards.first?.cardId == first)

        prediction = try await review.predict(card: first)
        try await review.answer(card: first, rating: .good, token: prediction.stateToken, elapsedMs: 2_000)
        #expect(try await review.queue().counts.due == 1)
        #expect(fake.reviews == ["again", "good"])
    }

    @Test func undoTakesBackTheLastAnswer() async throws {
        let fake = fakeWithWords()
        let review = fake.reviewClient()
        try await review.select(deck: "Korean::Kkul")
        let card = try #require(try await review.queue().cards.first).cardId
        let prediction = try await review.predict(card: card)
        try await review.answer(card: card, rating: .easy, token: prediction.stateToken, elapsedMs: 1_000)
        #expect(try await review.queue().counts.due == 1)
        try await review.undo()
        #expect(try await review.queue().counts.due == 2)
        #expect(fake.reviews.isEmpty)
    }

    @Test func cardNoteAndMedia() async throws {
        let fake = fakeWithWords()
        let anki = fake.client()
        _ = try await anki.storeMediaFile(name: "sagwa.mp3", data: Data([1, 2, 3]))
        let review = fake.reviewClient()
        try await review.select(deck: "Korean::Kkul::1 Beginner")
        let id = try #require(try await review.queue().cards.first).cardId
        let card = try await review.card(id)
        #expect(card.deck.name == "Korean::Kkul::1 Beginner")
        let note = try await review.note(card.noteId)
        let sounds = AnkiReview.soundFiles(in: note.fields["Front"] ?? "")
        #expect(sounds == ["sagwa.mp3"])
        #expect(try await review.media("sagwa.mp3").count == 3)
    }

    @Test func staleTokenIsAnAnkiError() async throws {
        let review = fakeWithWords().reviewClient()
        try await review.select(deck: "Korean")
        let card = try #require(try await review.queue().cards.first).cardId
        await #expect(throws: AnkiConnect.Failure.anki("Prediction/conversion token is stale.")) {
            try await review.answer(card: card, rating: .good, token: "old", elapsedMs: 0)
        }
    }

    @Test func availability() async {
        let fake = FakeAnki()
        #expect(await fake.reviewClient().isAvailable())
        fake.reviewAPI = false
        #expect(await !fake.reviewClient().isAvailable())
        fake.isRunning = false
        await #expect(throws: AnkiConnect.Failure.notReachable) { try await fake.reviewClient().decks() }
    }

    @Test func syncRunsThenFinishes() async throws {
        let fake = FakeAnki()
        let review = fake.reviewClient()
        let id = try await review.startSync()
        #expect(try await review.syncState(id) == .running)
        #expect(try await review.syncState(id) == .done)
        fake.syncFailure = "Sign in to AnkiWeb first."
        let again = try await review.startSync()
        #expect(try await review.syncState(again) == .failed("Sign in to AnkiWeb first."))
    }

    @Test func syncMakesOldTokensStale() async throws {
        let fake = fakeWithWords()
        let review = fake.reviewClient()
        try await review.select(deck: "Korean")
        let card = try #require(try await review.queue().cards.first).cardId
        let old = try await review.predict(card: card)
        _ = try await review.startSync()
        await #expect(throws: AnkiConnect.Failure.anki("Prediction/conversion token is stale.")) {
            try await review.answer(card: card, rating: .good, token: old.stateToken, elapsedMs: 0)
        }
        let fresh = try await review.predict(card: card)
        try await review.answer(card: card, rating: .good, token: fresh.stateToken, elapsedMs: 0)
        #expect(fake.reviews == ["good"])
    }

    @Test func text() {
        #expect(AnkiReview.cleanLabel("\u{2068}10m\u{2069}") == "10m")
        #expect(AnkiReview.soundFiles(in: "a[sound:x.mp3] b [sound:y z.wav]") == ["x.mp3", "y z.wav"])
        #expect(AnkiReview.soundFiles(in: "none").isEmpty)
        #expect(AnkiReview.Rating.allCases.map(\.key) == [1, 2, 3, 4])
    }
}
