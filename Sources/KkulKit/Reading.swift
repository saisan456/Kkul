import Foundation

/// A mined text as Kkul read it (S-039): its sentences and every place a dictionary word
/// occurs, so the text can be colored by status and scored. Offsets are UTF-16 within each
/// sentence; sentences are the cleaned ones Find Words reads (subtitle markup stripped).
public struct TextReading: Codable, Sendable, Equatable {
    public var sentences: [String]
    /// True where a sentence ended its line in the original text (else the next one follows on the same line).
    public var lineEnds: [Bool]
    public var occurrences: [Occurrence]

    public init(sentences: [String] = [], lineEnds: [Bool] = [], occurrences: [Occurrence] = []) {
        self.sentences = sentences
        self.lineEnds = lineEnds
        self.occurrences = occurrences
    }

    public struct Occurrence: Codable, Sendable, Hashable {
        public let sentence: Int
        public let start: Int
        public let end: Int
        /// The dictionary forms the chunk is read as (usually one; 보고싶어 → 보다, 싶다).
        public let lemmas: [String]

        public init(sentence: Int, start: Int, end: Int, lemmas: [String]) {
            self.sentence = sentence
            self.start = start
            self.end = end
            self.lemmas = lemmas
        }

        public var range: NSRange { NSRange(location: start, length: end - start) }
    }

    /// The status a chunk shows: its least-known word that isn't ignored (ignored when all are).
    public static func displayState(of occurrence: Occurrence, state: (String) -> WordKnowledge) -> WordKnowledge {
        occurrence.lemmas.map(state).filter(\.isCounted).min { $0.progress < $1.progress } ?? .ignored
    }

    /// How much of the text you know: every occurrence of every word counts (running words, the way
    /// reading coverage is measured), Learning and Known as understood, Ignored left out.
    public func comprehension(state: (String) -> WordKnowledge) -> Comprehension {
        var known = 0, counted = 0
        var unknown: Set<String> = []
        var stages: [WordKnowledge: Int] = [:]
        for occurrence in occurrences {
            for lemma in occurrence.lemmas {
                let knowledge = state(lemma)
                guard knowledge.isCounted else { continue }
                counted += 1
                stages[knowledge, default: 0] += 1
                if knowledge.countsAsKnown { known += 1 } else { unknown.insert(lemma) }
            }
        }
        return Comprehension(knownTokens: known, countedTokens: counted, newLemmas: unknown.count, stages: stages)
    }
}

/// "You know 87% of this text · 12 new words".
public struct Comprehension: Equatable, Sendable {
    public let knownTokens: Int
    public let countedTokens: Int
    /// Different words you don't know yet (New or Seen).
    public let newLemmas: Int
    /// Running words per stage (Ignored never counted), for the stage bar.
    public let stages: [WordKnowledge: Int]

    public init(knownTokens: Int, countedTokens: Int, newLemmas: Int, stages: [WordKnowledge: Int] = [:]) {
        self.knownTokens = knownTokens
        self.countedTokens = countedTokens
        self.newLemmas = newLemmas
        self.stages = stages
    }

    /// Each counted stage's share of the text, most known first, rounded so they add up to 100.
    public var shares: [(stage: WordKnowledge, percent: Int)] {
        guard countedTokens > 0 else { return [] }
        let order: [WordKnowledge] = [.known, .learning, .seen, .new]
        let exact = order.map { Double(stages[$0] ?? 0) * 100 / Double(countedTokens) }
        var rounded = exact.map { Int($0) }
        // Largest remainders get the leftover points.
        let left = 100 - rounded.reduce(0, +)
        for index in exact.indices.sorted(by: { exact[$0] - Double(rounded[$0]) > exact[$1] - Double(rounded[$1]) }).prefix(left) {
            rounded[index] += 1
        }
        return zip(order, rounded).filter { stages[$0.0, default: 0] > 0 }.map { (stage: $0.0, percent: $0.1) }
    }

    /// Rounded down, so 99.6% never shows as 100%. Nil with nothing to count.
    public var percent: Int? { countedTokens == 0 ? nil : knownTokens * 100 / countedTokens }
}
