import Foundation
#if PRIVATE_COURSE
import PrivateCourse
#endif

/// One grammar point: a pattern, what it means, how to attach it, and examples (S-023, S-027).
public struct GrammarPoint: Decodable, Sendable, Identifiable, Hashable {
    public struct Example: Codable, Sendable, Hashable {
        public let ko: String
        public let en: String
    }

    /// Where an item sits in NIKL's official list (국제 통용 한국어 표준 교육과정, 2017).
    public struct Official: Sendable, Hashable {
        /// 1–336, NIKL's own numbering.
        public let number: Int
        /// 1–6 (1–2 beginner, 3–4 intermediate, 5–6 advanced).
        public let level: Int
        /// 조사, 선어말어미, 연결어미, 전성어미, 종결어미, 표현.
        public let category: String
        /// The headword as NIKL lists it, without homograph numbers: "-을 수 있다".
        public let form: String
        /// Related forms NIKL lists with it.
        public let variants: String
        /// NIKL's short meaning tag, like 이유 or 감탄, or "".
        public let sense: String
    }

    /// Stable id, used for marks and Anki ("can-cant", "nikl-42").
    public let id: String
    /// The lesson it belongs to: level × 10 + category for NIKL, or a course's own lesson number.
    public let lesson: Int
    public let title: String
    /// The pattern as a learner reads it: "Verb stem + (으)ㄹ 수 있다".
    public let pattern: String
    public let meaning: String
    /// The closest Japanese grammar, or nil when there is none worth naming.
    public let japanese: String?
    /// How to attach it: one line per case (after a consonant, a vowel, ㄹ, ㅂ, 이다…).
    public let forms: [String]
    /// When to use it: casual or formal, which persons, which form is more common, traps.
    public let notes: [String]
    public let examples: [Example]
    /// Ids of points worth reading next to this one.
    public let related: [String]
    /// Patterns that find this point in text, in GrammarPattern syntax. Empty: never detected.
    public let detect: [String]
    public let official: Official?
    /// The course point this official item is taught as, if any; it shares that point's mark.
    public let sameAs: String?

    /// The id its New/Learning/Known mark is saved under.
    public var markID: String { sameAs ?? id }

    enum CodingKeys: String, CodingKey {
        case id, video, title, pattern, meaning, japanese, forms, notes, examples, related, detect
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        lesson = try c.decode(Int.self, forKey: .video)
        title = try c.decode(String.self, forKey: .title)
        pattern = try c.decode(String.self, forKey: .pattern)
        meaning = try c.decode(String.self, forKey: .meaning)
        japanese = try c.decodeIfPresent(String.self, forKey: .japanese)
        forms = try c.decodeIfPresent([String].self, forKey: .forms) ?? []
        notes = try c.decodeIfPresent([String].self, forKey: .notes) ?? []
        examples = try c.decodeIfPresent([Example].self, forKey: .examples) ?? []
        related = try c.decodeIfPresent([String].self, forKey: .related) ?? []
        detect = try c.decodeIfPresent([String].self, forKey: .detect) ?? []
        official = nil
        sameAs = nil
    }

    public init(id: String, lesson: Int, title: String, pattern: String, meaning: String, japanese: String?,
                forms: [String], notes: [String], examples: [Example], related: [String], detect: [String],
                official: Official?, sameAs: String?) {
        self.id = id
        self.lesson = lesson
        self.title = title
        self.pattern = pattern
        self.meaning = meaning
        self.japanese = japanese
        self.forms = forms
        self.notes = notes
        self.examples = examples
        self.related = related
        self.detect = detect
        self.official = official
        self.sameAs = sameAs
    }
}

/// A lesson of a catalog (one NIKL level's particles, endings or expressions, or a course's lesson).
public struct GrammarLesson: Sendable, Identifiable, Hashable {
    public let number: Int
    public let title: String
    public let points: [GrammarPoint]
    public var id: Int { number }

    public init(number: Int, title: String, points: [GrammarPoint]) {
        self.number = number
        self.title = title
        self.points = points
    }
}

#if PRIVATE_COURSE
/// The private course's names, from Private/Course: the public code names no course.
public enum CourseNames {
    /// The full name, for Settings and help.
    public static var name: String { CourseInfo.name }
    /// The short name, for the Grammar switch and a card's Source field.
    public static var shortName: String { CourseInfo.shortName }
    /// The Grammar page and its menu item.
    public static var pageTitle: String { CourseInfo.pageTitle }
    /// What the tour says about the course, after its name.
    public static var pitch: String { CourseInfo.pitch }
}
#endif

/// Which list a catalog is.
public enum GrammarSource: String, Sendable, CaseIterable, Identifiable {
    #if PRIVATE_COURSE
    case course
    #endif
    case nikl
    public var id: String { rawValue }
}

/// Every grammar point of one list, in lesson order.
public struct GrammarCatalog: Sendable {
    public let source: GrammarSource
    public let points: [GrammarPoint]
    /// Lesson number → its title ("Level 3 · Connective Endings").
    public let lessonTitles: [Int: String]

    #if PRIVATE_COURSE
    /// The private course (Private/Course).
    public static let beginner: GrammarCatalog = {
        do { return try GrammarCatalog(parts: BeginnerGrammar.parts, lessonTitles: BeginnerGrammar.videos) } catch {
            fatalError("The built-in grammar catalog is broken: \(error)")
        }
    }()

    /// Each part is a JSON array of points.
    public init(parts: [String], lessonTitles: [Int: String]) throws {
        source = .course
        points = try parts.flatMap { try JSONDecoder().decode([GrammarPoint].self, from: Data($0.utf8)) }
        self.lessonTitles = lessonTitles
    }
    #endif

    public static func of(_ source: GrammarSource) -> GrammarCatalog {
        switch source {
        #if PRIVATE_COURSE
        case .course: beginner
        #endif
        case .nikl: official
        }
    }

    public init(source: GrammarSource, points: [GrammarPoint], lessonTitles: [Int: String]) {
        self.source = source
        self.points = points
        self.lessonTitles = lessonTitles
    }

    public var lessons: [GrammarLesson] {
        Dictionary(grouping: points, by: \.lesson).keys.sorted().map { number in
            GrammarLesson(number: number, title: lessonTitles[number] ?? "\(number)",
                          points: points.filter { $0.lesson == number })
        }
    }

    /// "Level 3 · Connective Endings".
    public func lessonName(_ number: Int) -> String {
        #if PRIVATE_COURSE
        if source == .course { return "Video \(number) · \(lessonTitles[number] ?? "")" }
        #endif
        return lessonTitles[number] ?? "Level \(number / 10)"
    }

    /// "Level 3".
    public func shortLessonName(_ number: Int) -> String {
        #if PRIVATE_COURSE
        if source == .course { return "Video \(number)" }
        #endif
        return "Level \(number / 10)"
    }

    public func point(_ id: String) -> GrammarPoint? { points.first { $0.id == id } }

    /// Points whose title, pattern, meaning, notes or examples contain the query (any case, Hangul in any normal form).
    public func search(_ query: String) -> [GrammarPoint] {
        let q = query.precomposedStringWithCanonicalMapping.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return points }
        return points.filter { point in
            let haystack = [point.title, point.pattern, point.meaning, point.japanese ?? "", lessonTitles[point.lesson] ?? "",
                            point.official?.form ?? "", point.official?.variants ?? ""]
                + point.forms + point.notes + point.examples.flatMap { [$0.ko, $0.en] }
            return haystack.contains { $0.localizedCaseInsensitiveContains(q) }
        }
    }
}

/// Grammar detector syntax: a regular expression written in ordinary Hangul, matched against
/// decomposed text so a pattern can name parts of a syllable (S-026).
///   {ㄹ} {ㅆ} …   a final consonant (받침): "{ㄹ} 수" finds 갈 수, 먹을 수
///   {S}           any syllable;  {O} a syllable with no final;  {C} a syllable with a final
///   {A}           a syllable that ends a conjugated 아/어 form: no final, vowel ㅏ ㅐ ㅓ ㅕ ㅘ ㅙ ㅝ (해, 봐, 먹어)
///   {<}           start of a word;  {>} end of a word
/// A syllable with no final in the pattern never matches the start of one with a final
/// (수 doesn't match 숙), unless a final token follows it (하{ㅆ} matches 했).
/// Write alternatives as (을|를), never as [을를]: a syllable is several scalars once decomposed.
/// A quantifier after a syllable covers the whole syllable (이? is optional 이).
public enum GrammarPattern {
    static let finals: [Character: String] = [
        "ㄱ": "\u{11A8}", "ㄲ": "\u{11A9}", "ㄴ": "\u{11AB}", "ㄷ": "\u{11AE}", "ㄹ": "\u{11AF}", "ㅁ": "\u{11B7}",
        "ㅂ": "\u{11B8}", "ㅅ": "\u{11BA}", "ㅆ": "\u{11BB}", "ㅇ": "\u{11BC}", "ㅈ": "\u{11BD}", "ㅊ": "\u{11BE}",
        "ㅋ": "\u{11BF}", "ㅌ": "\u{11C0}", "ㅍ": "\u{11C1}", "ㅎ": "\u{11C2}",
    ]
    static let lead = "[\u{1100}-\u{1112}]", vowel = "[\u{1161}-\u{1175}]", tail = "[\u{11A8}-\u{11C2}]"
    static let jamo = "[\u{1100}-\u{11FF}]"

    public enum Failure: Error, Equatable { case unknownToken(String), badRegex(String) }

    /// The regular expression a pattern stands for, over NFD text.
    public static func expand(_ pattern: String) throws -> String {
        var out = ""
        let chars = Array(pattern)
        var i = 0
        func token(at index: Int) -> (String, Int)? {
            guard index < chars.count, chars[index] == "{", let close = chars[index...].firstIndex(of: "}") else { return nil }
            return (String(chars[(index + 1)..<close]), close + 1)
        }
        while i < chars.count {
            if let (name, next) = token(at: i) {
                switch name {
                case "S": out += "(?:\(lead)\(vowel)\(tail)?)"
                case "O": out += "(?:\(lead)\(vowel)(?!\(tail)))"
                case "C": out += "(?:\(lead)\(vowel)\(tail))"
                case "A": out += "(?:\(lead)[\u{1161}\u{1162}\u{1165}\u{1167}\u{116A}\u{116B}\u{116F}](?!\(tail)))"
                case "<": out += "(?<!\(jamo))"
                case ">": out += "(?!\(jamo))"
                default:
                    guard name.count == 1, let jong = finals[name.first!] else { throw Failure.unknownToken(name) }
                    out += jong
                }
                i = next
                continue
            }
            let ch = chars[i]
            if let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1, Hangul.isSyllable(scalar) {
                // Grouped, so a quantifier after a syllable applies to all of it (이?, 다가?).
                let decomposed = String(ch).decomposedStringWithCanonicalMapping
                let hasFinal = decomposed.unicodeScalars.count == 3
                let finalFollows = token(at: i + 1).map { finals[Character($0.0)] != nil && $0.0.count == 1 } ?? false
                out += !hasFinal && !finalFollows ? "(?:\(decomposed)(?!\(tail)))" : "(?:\(decomposed))"
            } else {
                out.append(ch)
            }
            i += 1
        }
        return out
    }

    public static func compile(_ pattern: String) throws -> NSRegularExpression {
        let expanded = try expand(pattern)
        do { return try NSRegularExpression(pattern: expanded) } catch { throw Failure.badRegex(pattern) }
    }
}

/// Finds which grammar points a text uses (S-026).
public struct GrammarFinder: Sendable {
    public struct Match: Sendable, Hashable {
        public let pointID: String
        /// The first sentence that uses it.
        public let sentence: String
        /// The matched words, recomposed (갈 수 있어).
        public let excerpt: String
    }

    private let detectors: [(id: String, regexes: [NSRegularExpression])]

    public init(catalog: GrammarCatalog) throws {
        detectors = try catalog.points.filter { !$0.detect.isEmpty }.map { point in
            (point.id, try point.detect.map(GrammarPattern.compile))
        }
    }

    /// Each detected point once, in the order of the catalog.
    public func find(in text: String) -> [Match] {
        let sentences = WordFinder.sentences(in: KoreanText.normalizeLines(text))
        let decomposed = sentences.map { $0.decomposedStringWithCanonicalMapping }
        var out: [Match] = []
        for detector in detectors {
            search: for (index, nfd) in decomposed.enumerated() {
                let range = NSRange(nfd.startIndex..., in: nfd)
                for regex in detector.regexes {
                    if let hit = regex.firstMatch(in: nfd, range: range), let r = Range(hit.range, in: nfd) {
                        out.append(Match(pointID: detector.id, sentence: sentences[index],
                                         excerpt: Self.excerpt(nfd, around: r)))
                        break search
                    }
                }
            }
        }
        return out
    }

    /// The whole words the match touches, recomposed.
    static func excerpt(_ nfd: String, around range: Range<String.Index>) -> String {
        // Walk scalars: a match can start or end inside a decomposed syllable.
        let scalars = nfd.unicodeScalars
        func isBreak(_ s: Unicode.Scalar) -> Bool { s.properties.isWhitespace || ".,!?".unicodeScalars.contains(s) }
        var start = range.lowerBound.samePosition(in: scalars) ?? scalars.startIndex
        var end = range.upperBound.samePosition(in: scalars) ?? scalars.endIndex
        while start > scalars.startIndex, !isBreak(scalars[scalars.index(before: start)]) { start = scalars.index(before: start) }
        while end < scalars.endIndex, !isBreak(scalars[end]) { end = scalars.index(after: end) }
        return String(String.UnicodeScalarView(scalars[start..<end]))
            .precomposedStringWithCanonicalMapping.trimmingCharacters(in: .whitespaces)
    }
}
