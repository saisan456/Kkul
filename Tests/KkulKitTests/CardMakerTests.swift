import Foundation
import Testing
@testable import KkulKit

struct CardMakerTests {
    func draft(_ korean: String, _ level: WordLevel) -> CardDraft {
        CardDraft(id: UUID(), korean: korean, senses: ["meaning"], shortTranslation: "meaning", sentence: "\(korean)요",
                  form: korean, pronunciation: "", japanese: ["いみ"], level: level)
    }

    @Test func addsIntoLevelDecks() async throws {
        let fake = FakeAnki()
        let maker = CardMaker(anki: fake.client()) { "Korean::Kkul::\($0.deckName)" }
        let drafts = [draft("친구", .beginner), draft("가꾸다", .intermediate), draft("그리움", .advanced)]
        let results = try await maker.add(drafts)
        #expect(results.values.allSatisfy { (try? $0.result.get()) != nil })
        #expect(fake.notes.map(\.deck) == ["Korean::Kkul::1 Beginner", "Korean::Kkul::2 Intermediate", "Korean::Kkul::3 Advanced"])
        #expect(fake.notes.first?.fields["Japanese"] == "いみ")
    }

    @Test func oneFailureDoesNotStopTheRest() async throws {
        let fake = FakeAnki()
        fake.failWords = ["실패"]
        let maker = CardMaker(anki: fake.client()) { "K::\($0.deckName)" }
        let drafts = [draft("친구", .beginner), draft("실패", .beginner), draft("바다", .beginner)]
        let results = try await maker.add(drafts)
        #expect(results.count == 3)
        #expect(results[drafts[1].id]?.result == .failure(.anki("cannot create note for unknown reason")))
        #expect(fake.notes.count == 2)
    }

    @Test func cancelStopsBetweenBatches() async throws {
        let fake = FakeAnki()
        var maker = CardMaker(anki: fake.client()) { "K::\($0.deckName)" }
        maker.batchSize = 2
        let drafts = (1...5).map { draft("단어\($0)", .beginner) }
        let calls = Counter()
        let results = try await maker.add(drafts, isCancelled: { calls.next() > 1 })
        #expect(results.count == 2)
        #expect(fake.notes.count == 2)
    }

    @Test func addsAudio() async throws {
        let fake = FakeAnki()
        var maker = CardMaker(anki: fake.client()) { "K::\($0.deckName)" }
        maker.audio = SpeechAudio()
        let results = try await maker.add([draft("먹다", .beginner)])
        #expect(results.values.first?.warnings == [])
        let audio = try #require(fake.notes.first?.fields["Audio"])
        #expect(audio.hasPrefix("[sound:kkul_") && audio.hasSuffix(".m4a]"))
        #expect((fake.media.values.first ?? 0) > 1_000)
    }

    @Test func missingVoiceStillAddsTheNote() async throws {
        let fake = FakeAnki()
        var maker = CardMaker(anki: fake.client()) { "K::\($0.deckName)" }
        maker.audio = SpeechAudio(voice: "Nobody")
        let results = try await maker.add([draft("먹다", .beginner)])
        #expect(fake.notes.count == 1)
        #expect(fake.notes.first?.fields["Audio"] == "")
        #expect(results.values.first?.warnings.first?.hasPrefix("No audio:") == true)
    }

    @Test func noAnkiMeansSetupFails() async {
        let fake = FakeAnki()
        fake.isRunning = false
        let maker = CardMaker(anki: fake.client()) { "K::\($0.deckName)" }
        await #expect(throws: CardMaker.SetupError.self) { try await maker.add([draft("친구", .beginner)]) }
    }
}

/// A thread-safe counter for @Sendable closures.
final class Counter: @unchecked Sendable { // @unchecked: guarded by lock
    private let lock = NSLock()
    private var value = 0
    func next() -> Int { lock.withLock { value += 1; return value } }
}
