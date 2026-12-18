import Foundation

/// Turns a conjugated Korean form back into candidate dictionary forms, with
/// Yomitan's Korean rules (KoreanRules.swift). Works on disassembled jamo.
///
/// The search is the one Yomitan uses: start from the text with no condition,
/// apply every rule whose suffix matches and whose input condition fits the
/// current one, and keep going breadth-first. A result whose condition is a
/// dictionary form (verb, adjective, 이다) can be looked up.
public struct Deinflector: Sendable {
    public struct Candidate: Hashable, Sendable {
        /// Disassembled jamo, like ㅁㅓㄱㄷㅏ.
        public let jamo: String
        /// Bit flags of the conditions this form satisfies. 0 means the text as written.
        public let conditions: UInt64
    }

    struct Rule: Sendable {
        let inflected: [Character]
        let deinflected: [Character]
        let conditionsIn: UInt64
        let conditionsOut: UInt64
    }

    /// Rules grouped by the last character of their inflected suffix.
    private let rulesByLast: [Character: [Rule]]
    private let emptySuffixRules: [Rule]
    public let verbFlag: UInt64
    public let adjectiveFlag: UInt64
    public let copulaFlag: UInt64
    public var dictionaryFormFlags: UInt64 { verbFlag | adjectiveFlag | copulaFlag }

    public static let shared = Deinflector()

    private init() {
        struct Payload: Decodable {
            let dictionaryForms: [String]
            let rules: [[RuleField]]
        }
        enum RuleField: Decodable {
            case text(String), list([String])
            init(from decoder: Decoder) throws {
                let c = try decoder.singleValueContainer()
                if let s = try? c.decode(String.self) { self = .text(s) } else { self = .list(try c.decode([String].self)) }
            }
            var text: String { if case .text(let s) = self { s } else { "" } }
            var list: [String] { if case .list(let l) = self { l } else { [] } }
        }
        let payload: Payload
        do {
            payload = try JSONDecoder().decode(Payload.self, from: Data(KoreanRules.json.utf8))
        } catch {
            fatalError("KoreanRules.json is broken: \(error)")
        }
        var bits: [String: UInt64] = [:]
        func flags(_ names: [String]) -> UInt64 {
            names.reduce(0) { result, name in
                if bits[name] == nil { bits[name] = 1 << UInt64(bits.count) }
                return result | bits[name]!
            }
        }
        var byLast: [Character: [Rule]] = [:]
        var empty: [Rule] = []
        for fields in payload.rules where fields.count == 4 {
            let rule = Rule(inflected: Array(fields[0].text), deinflected: Array(fields[1].text),
                            conditionsIn: flags(fields[2].list), conditionsOut: flags(fields[3].list))
            if let last = rule.inflected.last { byLast[last, default: []].append(rule) } else { empty.append(rule) }
        }
        precondition(bits.count <= 64, "too many rule conditions for a 64-bit mask")
        rulesByLast = byLast
        emptySuffixRules = empty
        verbFlag = bits["v"] ?? 0
        adjectiveFlag = bits["adj"] ?? 0
        copulaFlag = bits["ida"] ?? 0
    }

    /// Every form reachable from `jamo`, starting with `jamo` itself (conditions 0).
    public func candidates(forJamo jamo: String, limit: Int = 600) -> [Candidate] {
        let start = Candidate(jamo: jamo, conditions: 0)
        var results = [start]
        var seen: Set<Candidate> = [start]
        var index = 0
        while index < results.count, results.count < limit {
            let current = results[index]
            index += 1
            let text = Array(current.jamo)
            guard let last = text.last else { continue }
            for rule in (rulesByLast[last] ?? []) + emptySuffixRules {
                guard current.conditions == 0 || current.conditions & rule.conditionsIn != 0 else { continue }
                guard rule.inflected.count <= text.count, text.suffix(rule.inflected.count).elementsEqual(rule.inflected) else { continue }
                let next = Candidate(jamo: String(text.dropLast(rule.inflected.count) + rule.deinflected),
                                     conditions: rule.conditionsOut)
                if !next.jamo.isEmpty, seen.insert(next).inserted { results.append(next) }
            }
        }
        return results
    }

    /// True when a candidate with these conditions may match a dictionary
    /// entry with this part of speech (KRDICT tags like "동사 초급").
    public func accepts(conditions: UInt64, partOfSpeech: String) -> Bool {
        if conditions == 0 { return true }
        if conditions & verbFlag != 0, partOfSpeech.contains("동사") { return true }
        if conditions & adjectiveFlag != 0, partOfSpeech.contains("형용사") { return true }
        return false
    }

    /// True when the text, read as a whole, is a form of the copula 이다
    /// (이에요, 예요, 였어요, 입니다…), which attaches to nouns.
    public func isCopulaForm(_ text: String) -> Bool {
        let target = Hangul.disassemble("이다")
        for prefix in ["", "이"] {
            let jamo = Hangul.disassemble(prefix + text)
            if candidates(forJamo: jamo).contains(where: { $0.jamo == target && ($0.conditions & copulaFlag != 0 || $0.conditions == 0) }) {
                return true
            }
        }
        return false
    }
}
