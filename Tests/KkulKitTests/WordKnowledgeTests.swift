import Foundation
import Testing
@testable import KkulKit

@Test("Status precedence", arguments: [
    (WordMarkKind.none, false, false, WordKnowledge.new),
    (.none, false, true, .seen),
    (.none, true, false, .learning),
    (.none, true, true, .learning),
    (.known, false, false, .known),
    (.known, true, true, .known),
    (.ignored, true, true, .ignored),
    (.ignored, false, false, .ignored),
] as [(WordMarkKind, Bool, Bool, WordKnowledge)])
func precedence(mark: WordMarkKind, inDeck: Bool, seen: Bool, expected: WordKnowledge) {
    #expect(WordKnowledge.resolve(mark: mark, inDeck: inDeck, seen: seen) == expected)
}

private func reading(_ lemmas: [[String]]) -> TextReading {
    TextReading(sentences: ["x"], lineEnds: [true],
                occurrences: lemmas.enumerated().map { .init(sentence: 0, start: $0.offset, end: $0.offset + 1, lemmas: $0.element) })
}

@Test func comprehensionCountsRunningWords() {
    // 있다 three times (known), 그리움 once (new): 3 of 4 running words.
    let states: [String: WordKnowledge] = ["있다": .known, "그리움": .new]
    let score = reading([["있다"], ["있다"], ["그리움"], ["있다"]]).comprehension { states[$0] ?? .new }
    #expect(score.knownTokens == 3 && score.countedTokens == 4 && score.newLemmas == 1)
    #expect(score.percent == 75)
}

@Test func ignoredWordsLeaveTheScore() {
    let states: [String: WordKnowledge] = ["가다": .learning, "헐": .ignored, "날씨": .seen]
    let score = reading([["가다"], ["헐"], ["날씨"]]).comprehension { states[$0] ?? .new }
    #expect(score.countedTokens == 2 && score.knownTokens == 1)
    #expect(score.percent == 50)
}

@Test func emptyTextHasNoScore() {
    #expect(TextReading().comprehension { _ in .known }.percent == nil)
}

@Test func percentRoundsDown() {
    let states = ["a": WordKnowledge.known, "b": .new]
    let lemmas = Array(repeating: ["a"], count: 199) + [["b"]]
    #expect(reading(lemmas).comprehension { states[$0] ?? .new }.percent == 99)
}

@Test func chunkWithTwoWordsCountsTwiceAndShowsTheLeastKnown() {
    let states: [String: WordKnowledge] = ["보다": .known, "싶다": .seen]
    let r = reading([["보다", "싶다"]])
    #expect(r.comprehension { states[$0] ?? .new }.countedTokens == 2)
    #expect(TextReading.displayState(of: r.occurrences[0]) { states[$0] ?? .new } == .seen)
    #expect(TextReading.displayState(of: .init(sentence: 0, start: 0, end: 1, lemmas: ["헐"])) { _ in .ignored } == .ignored)
}

@Test func readingSurvivesSaving() throws {
    let r = reading([["가다"], ["보다", "싶다"]])
    let data = try JSONEncoder().encode(r)
    #expect(try JSONDecoder().decode(TextReading.self, from: data) == r)
}

private func smallStore() throws -> DictionaryStore {
    let store = try DictionaryStore(url: FileManager.default.temporaryDirectory.appending(path: "kkul-knowledge-\(UUID().uuidString).sqlite"))
    _ = try store.addDictionary(title: "KRDICT", revision: "1", kind: .translations, terms: [
        ("먹다", "동사", "초급", ["eat"]), ("학교", "명사", "초급", ["school"]), ("사다", "동사", "초급", ["buy"]),
        ("가다", "동사", "초급", ["go"]),
    ])
    return store
}

@Test func findReturnsEveryOccurrenceWithItsRange() throws {
    let text = "학교에서 먹었어요. 또 먹어요!\n학교 가요"
    let result = try WordFinder(store: smallStore()).find(in: text)
    let r = result.reading
    #expect(r.sentences == ["학교에서 먹었어요.", "또 먹어요!", "학교 가요"])
    #expect(r.lineEnds == [false, true, true])
    // 먹다 appears twice, in two forms; every occurrence is there.
    #expect(r.occurrences.filter { $0.lemmas == ["먹다"] }.count == 2)
    for occurrence in r.occurrences {
        let chunk = (r.sentences[occurrence.sentence] as NSString).substring(with: occurrence.range)
        #expect(chunk.unicodeScalars.allSatisfy(Hangul.isSyllable), "\(chunk)")
    }
    let first = r.occurrences[0]
    #expect((r.sentences[0] as NSString).substring(with: first.range) == "학교에서" && first.lemmas == ["학교"])
}

@Test func deckWordsBecomeDictionaryForms() throws {
    let finder = WordFinder(store: try smallStore())
    let lemmas = try finder.deckLemmas(["먹었어요", "사다", "학교"])
    #expect(lemmas.isSuperset(of: ["먹다", "사다", "학교", "먹었어요"]))
    #expect(!lemmas.contains("사")) // 사다 stays whole
}

@Test func stagesSplitTheTextAndAddUpTo100() {
        let reading = TextReading(sentences: ["x"], lineEnds: [true], occurrences: [
            .init(sentence: 0, start: 0, end: 1, lemmas: ["a"]),
            .init(sentence: 0, start: 0, end: 1, lemmas: ["b"]),
            .init(sentence: 0, start: 0, end: 1, lemmas: ["c"]),
            .init(sentence: 0, start: 0, end: 1, lemmas: ["z"]),
        ])
        let states: [String: WordKnowledge] = ["a": .known, "b": .seen, "c": .new, "z": .ignored]
        let score = reading.comprehension { states[$0] ?? .new }
        #expect(score.stages == [.known: 1, .seen: 1, .new: 1])
        let shares = score.shares
        #expect(shares.map(\.stage) == [.known, .seen, .new])
        #expect(shares.map(\.percent).reduce(0, +) == 100)
        #expect(score.percent == 33)
    }
