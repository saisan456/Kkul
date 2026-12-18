import Foundation
import Testing
@testable import KkulKit

struct NoteTypeTests {
    let decks = WordLevel.allCases.map { "Korean::Kkul::\($0.deckName)" }

    @Test func createsNoteTypeAndDecks() async throws {
        let fake = FakeAnki()
        try await NoteType.ensure(in: fake.client(), decks: decks)
        #expect(fake.models[NoteType.name] == NoteType.fields)
        #expect(fake.templates[NoteType.name] == ["Korean → English", "English → Korean"])
        #expect(fake.decks.isSuperset(of: decks))
        // A second run changes nothing.
        try await NoteType.ensure(in: fake.client(), decks: decks)
        #expect(fake.calls.filter { $0 == "createModel" }.count == 1)
        #expect(fake.calls.filter { $0 == "createDeck" }.count == 3)
    }

    @Test func addsMissingFieldsOnly() async throws {
        let fake = FakeAnki()
        fake.addModel(NoteType.name, fields: ["Korean", "Translation", "My Notes"])
        try await NoteType.ensure(in: fake.client(), decks: decks)
        let fields = try #require(fake.models[NoteType.name])
        #expect(Set(fields) == Set(NoteType.fields + ["My Notes"]))
        #expect(!fake.calls.contains("createModel"))
    }

    @Test func noteFields() {
        let fields = NoteType.fields(korean: "먹다", senses: ["eat; have", "take <medicine>"], shortTranslation: "eat",
                                     sentence: "밥을 먹었어요 & 잤어요", form: "먹었어요", pronunciation: "먹따", level: .beginner)
        #expect(fields["Translation"] == "<ol><li>eat; have</li><li>take &lt;medicine&gt;</li></ol>")
        #expect(fields["Sentence"] == "밥을 <b>먹었어요</b> &amp; 잤어요")
        #expect(fields["Pronunciation"] == "먹따")
        #expect(fields["Level"] == "Beginner")
        #expect(Set(fields.keys) == Set(NoteType.fields))
        #expect(NoteType.fields(korean: "학교", senses: ["school"], shortTranslation: "school", sentence: "", form: "",
                                pronunciation: "학교", level: .beginner)["Pronunciation"] == "")
        #expect(NoteType.tags(for: .intermediate) == ["kkul", "kkul::intermediate"])
    }
}
