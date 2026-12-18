import Foundation

/// A word found in pasted text, in dictionary form.
public struct FoundWord: Hashable, Sendable {
    /// Dictionary form, like 먹다.
    public let korean: String
    /// How it first appeared in the text, like 먹었어요.
    public let form: String
    /// The sentence (line) where it first appeared.
    public let sentence: String
    public let partOfSpeech: String
    /// KRDICT level: "초급", "중급", "고급", or "".
    public let dictionaryLevel: String
    public let senses: [String]
    public let frequencyRank: Int?
    public let pronunciation: String?
    /// Other dictionary forms the same text could be (들었어 → 듣다 or 들다).
    public let alternatives: [String]
    /// How many times it appears in the text.
    public let count: Int
    /// Japanese equivalents from a Korean→Japanese dictionary (KRDICT JP), like しせい【姿勢】.
    public var japanese: [String] = []

    public init(korean: String, form: String, sentence: String, partOfSpeech: String, dictionaryLevel: String, senses: [String],
                frequencyRank: Int?, pronunciation: String?, alternatives: [String], count: Int, japanese: [String] = []) {
        self.korean = korean
        self.form = form
        self.sentence = sentence
        self.partOfSpeech = partOfSpeech
        self.dictionaryLevel = dictionaryLevel
        self.senses = senses
        self.frequencyRank = frequencyRank
        self.pronunciation = pronunciation
        self.alternatives = alternatives
        self.count = count
        self.japanese = japanese
    }
}

/// The result of reading one text.
public struct FindResult: Sendable {
    public var words: [FoundWord]
    /// Hangul chunks no enabled dictionary could explain.
    public var notInDictionary: [String]
    /// Every occurrence of every word, for coloring the text by status and the score (S-039).
    public var reading = TextReading()
}

/// Finds the vocabulary in Korean text: splits it into space-separated
/// chunks (eojeol), turns each into dictionary form with the Deinflector,
/// and looks the forms up in the enabled dictionaries.
public struct WordFinder {
    let store: DictionaryStore
    let deinflector = Deinflector.shared

    /// Parts of speech that are grammar, not vocabulary.
    static let grammarTags = ["조사", "어미", "접사", "문법‧표현", "품사_없음"]

    /// Particles that can follow a noun, longest first so chains match greedily.
    static let particles: [String] = [
        "에게서", "한테서", "으로서", "으로써", "이라도", "이든지", "이나마", "께서는", "께서도",
        "에서", "에게", "한테", "께서", "으로", "로서", "로써", "이랑", "하고", "까지", "부터", "보다", "처럼",
        "같이", "마다", "조차", "마저", "밖에", "이나", "나마", "든지", "이든", "라도", "커녕", "만큼", "대로",
        "이", "가", "은", "는", "을", "를", "의", "에", "께", "로", "와", "과", "랑", "도", "만", "나", "든", "요", "들", "뿐", "야", "아",
    ]

    /// What may follow an adverb in the same chunk (아직도, 많이는).
    static let adverbTails: Set<String> = ["도", "은", "는", "만", "요", "까지", "부터", "이나", "나"]

    /// The language whose dictionaries decide which words are found: English when an English
    /// translation dictionary is on. Other languages only add a second translation.
    let primaryLanguage: String?
    /// Each dictionary's place in the user's order (Dictionaries page), 0 first.
    let order: [Int64: Int]

    /// Kiwi, when someone picked it: it reads each sentence first, and the rules take over for
    /// whatever its readings don't find in the dictionaries (S-037).
    public var kiwi: KiwiAnalyzer?

    public init(store: DictionaryStore, kiwi: KiwiAnalyzer? = nil) {
        self.kiwi = kiwi
        self.store = store
        let translations = ((try? store.dictionaries()) ?? []).filter { $0.kind == .translations && $0.isEnabled }
        primaryLanguage = translations.contains { $0.language == "en" } ? "en" : nil
        order = Dictionary(uniqueKeysWithValues: ((try? store.dictionaries()) ?? []).enumerated().map { ($1.id, $0) })
    }

    private func isPrimary(_ entry: TermEntry) -> Bool {
        primaryLanguage == nil || entry.language == primaryLanguage
    }

    public func find(in text: String) throws -> FindResult {
        var order: [String] = []
        var found: [String: FoundWord] = [:]
        var counts: [String: Int] = [:]
        var unknown: [String] = []
        var seenChunks: [String: [Parse]] = [:]

        var reading = TextReading()
        for (index, (sentence, endsLine)) in Self.sentencesWithBreaks(in: KoreanText.normalizeLines(text)).enumerated() {
            reading.sentences.append(sentence)
            reading.lineEnds.append(endsLine)
            let morphemes = kiwi?.analyze(sentence)
            for (chunk, range) in Self.chunkRanges(in: sentence) {
                try Task.checkCancellation()
                let parses: [Parse]
                if let morphemes {
                    // Kiwi reads in context, so the same chunk can mean different words: no cache.
                    parses = try analyze(chunk, kiwi: morphemes.filter { range.contains($0.offset) })
                } else if let cached = seenChunks[chunk] { parses = cached } else {
                    parses = try analyze(chunk)
                    seenChunks[chunk] = parses
                }
                if parses.isEmpty {
                    if !unknown.contains(chunk), !isGrammarOnly(chunk) { unknown.append(chunk) }
                    continue
                }
                if !parses.isEmpty {
                    reading.occurrences.append(.init(sentence: index, start: range.lowerBound, end: range.upperBound,
                                                     lemmas: parses.map(\.lemma)))
                }
                for parse in parses {
                    counts[parse.lemma, default: 0] += 1
                    guard found[parse.lemma] == nil else { continue }
                    order.append(parse.lemma)
                    found[parse.lemma] = try makeWord(parse, sentence: sentence)
                }
            }
        }
        let words = order.compactMap { lemma in
            found[lemma].map { word in
                FoundWord(korean: word.korean, form: word.form, sentence: word.sentence, partOfSpeech: word.partOfSpeech,
                          dictionaryLevel: word.dictionaryLevel, senses: word.senses, frequencyRank: word.frequencyRank,
                          pronunciation: word.pronunciation, alternatives: word.alternatives, count: counts[lemma] ?? 1,
                          japanese: word.japanese)
            }
        }
        return FindResult(words: words, notInDictionary: unknown, reading: reading)
    }

    // MARK: Analysis

    struct Parse: Hashable {
        let lemma: String
        let form: String
        let entry: TermEntry
        let rank: Int
        let alternatives: [String]
    }

    private struct Option {
        let lemma: String
        let entry: TermEntry
        let length: Int
        let rank: Int
        /// 0 for likely readings, 1 for weak ones (a bare stem, or an unlevelled noun before particles).
        let tier: Int
        /// The text is this word as written, not a conjugation of another one.
        let asWritten: Bool
        var levelOrder: Int { WordFinder.levelOrder(entry.level) }
    }

    /// One way to read a piece of text.
    private struct Reading {
        let lemma: String
        let entry: TermEntry
        /// The text is this noun (or pronoun, numeral) exactly as written, so particles may follow it.
        let isNominal: Bool
        let asWritten: Bool
        /// The text is an adverb exactly as written (아직), which takes a few particles (아직도).
        let isAdverb: Bool
        /// The text is only a verb stem with 다 added (참 → 참다), which rarely stands alone.
        let isBareStem: Bool
        /// A pronoun, or a levelled noun whose frequency rank isn't inflated by a particle of the same spelling.
        let isStrongNoun: Bool
    }

    /// Dictionary forms in one chunk. Usually one; two for run-together compounds (보고싶어 → 보다, 싶다).
    func analyze(_ chunk: String) throws -> [Parse] {
        let syllables = Array(chunk)
        var options: [Option] = []
        var complete: [Option] = []
        for length in stride(from: syllables.count, through: 1, by: -1) {
            let rest = String(syllables[length...])
            for reading in try readings(String(syllables[0..<length])) {
                let rank = try rank(of: reading.lemma)
                let tier = rest.isEmpty ? (reading.isBareStem ? 1 : 0) : (reading.isStrongNoun ? 0 : 1)
                let option = Option(lemma: reading.lemma, entry: reading.entry, length: length, rank: rank, tier: tier,
                                    asWritten: reading.asWritten)
                options.append(option)
                // Particles and 이다 follow nouns, never a conjugated verb.
                if rest.isEmpty || rest == "요" || (reading.isNominal && isTail(rest)) || (reading.isAdverb && Self.adverbTails.contains(rest)) {
                    complete.append(option)
                }
            }
        }
        guard !options.isEmpty else { return [] }

        // Prefer readings that explain the whole chunk, then likely ones, then easier levels (rare homographs
        // share a common word's frequency rank), then the word as written, then common words, then longer matches.
        // With no complete reading, take the longest match and read the rest separately.
        let pool = complete.isEmpty ? options : complete
        let key = complete.isEmpty ? { (o: Option) in [-o.length, o.tier, o.levelOrder, o.asWritten ? 0 : 1, o.rank] }
            : { (o: Option) in [o.tier, o.levelOrder, o.asWritten ? 0 : 1, o.rank, -o.length] }
        let best = pool.min { key($0).lexicographicallyPrecedes(key($1)) }!
        let alternatives = pool.filter { $0.lemma != best.lemma && $0.tier == best.tier }
            .sorted { key($0).lexicographicallyPrecedes(key($1)) }
            .map(\.lemma).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        // A complete reading owns the whole chunk (학교에서), so the sentence can bold all of it.
        let form = complete.isEmpty ? String(syllables[0..<best.length]) : chunk
        let parse = Parse(lemma: best.lemma, form: form, entry: best.entry,
                          rank: best.rank, alternatives: Array(alternatives.prefix(3)))
        guard complete.isEmpty, best.length < syllables.count else { return [parse] }
        // Nothing explained the whole chunk: read the rest as its own chunk.
        let rest = String(syllables[best.length...])
        return [parse] + (try analyze(rest)).filter { $0.lemma != parse.lemma }
    }

    /// Every dictionary form this exact text can be, with its main entry.
    private func readings(_ text: String) throws -> [Reading] {
        let jamo = Hangul.disassemble(text)
        let stemJamo = jamo + Hangul.disassemble("다")
        var results: [Reading] = []
        for candidate in deinflector.candidates(forJamo: jamo) {
            guard candidate.conditions == 0 || candidate.conditions & deinflector.dictionaryFormFlags != 0 else { continue }
            for entry in try store.entries(jamo: candidate.jamo) where isPrimary(entry) {
                guard deinflector.accepts(conditions: candidate.conditions, partOfSpeech: entry.partOfSpeech),
                      !Self.isGrammar(entry) else { continue }
                guard let main = try mainEntry(for: entry.lemma, fallback: entry) else { continue }
                let asWritten = candidate.conditions == 0 && !entry.isFormOfOtherWord && entry.term == text
                let isNominal = asWritten && ["명사", "대명사", "수사"].contains { entry.partOfSpeech.contains($0) }
                let isPronoun = asWritten && entry.partOfSpeech.contains("대명사")
                // A consonant-final stem never stands alone (참 is not 참다); a vowel-final one can (사 먹다).
                let endsInConsonant = text.unicodeScalars.last.map { ($0.value - 0xAC00) % 28 != 0 } ?? false
                let reading = Reading(
                    lemma: main.term, entry: main, isNominal: isNominal, asWritten: asWritten,
                    isAdverb: asWritten && entry.partOfSpeech.contains("부사"),
                    isBareStem: endsInConsonant && Hangul.disassemble(main.term) == stemJamo && !asWritten,
                    isStrongNoun: isPronoun || (isNominal && !entry.level.isEmpty && !Self.particles.contains(text)))
                if let index = results.firstIndex(where: { $0.lemma == reading.lemma }) {
                    let old = results[index]
                    if (reading.isNominal && !old.isNominal) || (reading.isStrongNoun && !old.isStrongNoun)
                        || (reading.isAdverb && !old.isAdverb) || (!reading.isBareStem && old.isBareStem) {
                        results[index] = Reading(lemma: old.lemma, entry: old.entry,
                                                 isNominal: old.isNominal || reading.isNominal,
                                                 asWritten: old.asWritten || reading.asWritten,
                                                 isAdverb: old.isAdverb || reading.isAdverb,
                                                 isBareStem: old.isBareStem && reading.isBareStem,
                                                 isStrongNoun: old.isStrongNoun || reading.isStrongNoun)
                    }
                } else {
                    results.append(reading)
                }
            }
        }
        return results
    }

    /// The best real entry for a dictionary form: the easiest level first (주 "week" before 주 "stock"),
    /// then the one with the most senses.
    private func mainEntry(for lemma: String, fallback: TermEntry) throws -> TermEntry? {
        let entries = try store.entries(lemma: lemma).filter { isPrimary($0) && !Self.isGrammar($0) && !$0.senses.isEmpty && !$0.partOfSpeech.contains("보조") }
        // English first (the cards are English), then the user's dictionary order, then the easiest level, then the most senses.
        let key = { (e: TermEntry) in
            [e.language == "en" ? 0 : 1, order[e.dictionaryID] ?? 0, Self.levelOrder(e.level), -e.senses.count]
        }
        if let best = entries.min(by: { key($0).lexicographicallyPrecedes(key($1)) }) {
            return best
        }
        return fallback.senses.isEmpty || fallback.partOfSpeech.contains("보조") ? nil : fallback
    }

    /// Frequency rank, with X하다 / X되다 verbs falling back to the noun X. Unknown words rank last.
    private func rank(of lemma: String) throws -> Int {
        if let rank = try store.frequencyRank(lemma) { return rank }
        for suffix in ["하다", "되다", "시키다", "스럽다", "롭다"] where lemma.hasSuffix(suffix) && lemma.count > suffix.count {
            if let rank = try store.frequencyRank(String(lemma.dropLast(suffix.count))) { return rank + 1 }
        }
        return Int.max / 2
    }

    /// True when what follows a noun is only particles or a form of 이다.
    func isTail(_ rest: String) -> Bool {
        if rest.isEmpty { return true }
        return isParticleChain(rest) || deinflector.isCopulaForm(rest) || copulaAfterParticles(rest)
    }

    private func isParticleChain(_ text: String) -> Bool {
        if text.isEmpty { return true }
        for particle in Self.particles where text.hasPrefix(particle) {
            if isParticleChain(String(text.dropFirst(particle.count))) { return true }
        }
        return false
    }

    private func copulaAfterParticles(_ text: String) -> Bool {
        let chars = Array(text)
        guard chars.count > 1 else { return false }
        for split in 1..<chars.count where isParticleChain(String(chars[..<split])) {
            if deinflector.isCopulaForm(String(chars[split...])) { return true }
        }
        return false
    }

    private func isGrammarOnly(_ chunk: String) -> Bool {
        isParticleChain(chunk)
    }

    /// 초급 0, 중급 1, 고급 2, no level 3.
    static func levelOrder(_ level: String) -> Int {
        ["초급", "중급", "고급"].firstIndex(of: level) ?? 3
    }

    static func isGrammar(_ entry: TermEntry) -> Bool {
        grammarTags.contains { entry.partOfSpeech.contains($0) || entry.level.contains($0) }
    }

    /// Senses come from every entry of the word at the main entry's level, so 정말 gets both
    /// "fact" (noun) and "truly" (adverb), while 주 "week" leaves out the advanced 주 "stock".
    func makeWord(_ parse: Parse, sentence: String) throws -> FoundWord {
        var senses = parse.entry.senses
        for entry in try store.entries(lemma: parse.lemma)
        where entry.level == parse.entry.level && entry.language == parse.entry.language
            && !Self.isGrammar(entry) && !entry.partOfSpeech.contains("보조") {
            for sense in entry.senses where !senses.contains(sense) { senses.append(sense) }
        }
        var japanese: [String] = []
        for entry in try store.entries(lemma: parse.lemma) where entry.language == "ja" {
            for item in Self.japaneseEquivalents(entry.senses) where !japanese.contains(item) { japanese.append(item) }
        }
        return FoundWord(korean: parse.lemma, form: parse.form, sentence: sentence, partOfSpeech: parse.entry.partOfSpeech,
                  dictionaryLevel: parse.entry.level, senses: senses,
                  frequencyRank: parse.rank >= Int.max / 2 ? nil : parse.rank,
                  pronunciation: try store.pronunciation(parse.lemma), alternatives: parse.alternatives, count: 1,
                  japanese: Array(japanese.prefix(4)))
    }

    /// The Japanese equivalents in a KRDICT JP entry. Its lines are: the headword, then per sense
    /// "1.しせい【姿勢】", a Korean definition, and a Japanese definition. An entry with one sense
    /// has no number, so its second line is the equivalent.
    static func japaneseEquivalents(_ lines: [String]) -> [String] {
        let numbered = lines.compactMap { line -> String? in
            guard let match = line.firstMatch(of: /^\d+\.\s*(.+)$/) else { return nil }
            return String(match.1)
        }
        let candidates = numbered.isEmpty ? Array(lines.dropFirst().prefix(1)) : numbered
        return candidates
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { line in
                !line.isEmpty && !line.contains("対訳語無し")
                    && line.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }
                    && !line.unicodeScalars.contains(where: Hangul.isSyllable)
            }
    }

    // MARK: Text

    /// Sentences: each line, split again after . ? ! and similar marks.
    static func sentences(in text: String) -> [String] {
        sentencesWithBreaks(in: text).map(\.0)
    }

    /// Sentences, and whether each one ended its line (so a reading view can keep the lines).
    static func sentencesWithBreaks(in text: String) -> [(String, Bool)] {
        text.components(separatedBy: .newlines).map(KoreanText.stripSubtitleMarkup).flatMap { line -> [(String, Bool)] in
            var parts: [String] = []
            var current = ""
            for ch in line {
                current.append(ch)
                if ".?!。？！…".contains(ch) {
                    parts.append(current)
                    current = ""
                }
            }
            parts.append(current)
            let kept = parts.map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { $0.contains(where: { $0.unicodeScalars.contains(where: Hangul.isSyllable) }) }
            return kept.enumerated().map { ($1, $0 == kept.count - 1) }
        }
    }

    /// The dictionary forms of the words in your Anki deck (S-039). Anki gives raw Hangul from
    /// the cards' word fields, usually already the dictionary form: each is kept, and a form the
    /// dictionaries don't have as written also adds the word it's read as (먹었어요 → 먹다).
    public func deckLemmas(_ raw: Set<String>) throws -> Set<String> {
        var lemmas = raw
        for word in raw {
            try Task.checkCancellation()
            if try readings(word).contains(where: { $0.lemma == word }) { continue }
            if let first = try analyze(word).first?.lemma { lemmas.insert(first) }
        }
        return lemmas
    }

    /// Runs of Hangul syllables.
    /// Each run of Hangul with its UTF-16 range in the sentence (Kiwi counts UTF-16 units).
    static func chunkRanges(in sentence: String) -> [(String, Range<Int>)] {
        var result: [(String, Range<Int>)] = []
        var current = "", start = 0, offset = 0
        for scalar in sentence.unicodeScalars {
            if Hangul.isSyllable(scalar) {
                if current.isEmpty { start = offset }
                current.unicodeScalars.append(scalar)
            } else if !current.isEmpty {
                result.append((current, start..<offset))
                current = ""
            }
            offset += scalar.utf16.count
        }
        if !current.isEmpty { result.append((current, start..<offset)) }
        return result
    }

    /// A chunk read with Kiwi's morphemes first: each word Kiwi sees that the dictionaries
    /// know becomes a parse, with the rules' reading offered as another match when they differ.
    /// Whatever Kiwi can't confirm falls back to the rules alone.
    func analyze(_ chunk: String, kiwi morphemes: [KiwiAnalyzer.Morpheme]) throws -> [Parse] {
        let rules = try analyze(chunk)
        var confirmed: [String: Parse] = [:]
        // Confirmed straight in the dictionaries: reading the dictionary form with the rules
        // could split it again (사다 → 사 + 다, 길이 → 길 + 이).
        let words = KiwiAnalyzer.words(morphemes) { word in
            if confirmed[word] != nil { return true }
            guard let reading = try? readings(word).first(where: { $0.lemma == word }),
                  let rank = try? rank(of: word) else { return false }
            confirmed[word] = Parse(lemma: word, form: word, entry: reading.entry, rank: rank, alternatives: [])
            return true
        }
        let parses = words.compactMap { word -> Parse? in
            guard let parse = confirmed[word] else { return nil }
            let others = ([rules.first?.lemma].compactMap { $0 } + (rules.first?.alternatives ?? []))
                .filter { $0 != word }
            return Parse(lemma: word, form: chunk, entry: parse.entry, rank: parse.rank,
                         alternatives: Array(others.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.prefix(3)))
        }
        return parses.isEmpty ? rules : parses
    }

    static func chunks(in sentence: String) -> [String] {
        var chunks: [String] = []
        var current = ""
        for scalar in sentence.unicodeScalars {
            if Hangul.isSyllable(scalar) { current.unicodeScalars.append(scalar) } else if !current.isEmpty {
                chunks.append(current)
                current = ""
            }
        }
        if !current.isEmpty { chunks.append(current) }
        return chunks
    }
}
