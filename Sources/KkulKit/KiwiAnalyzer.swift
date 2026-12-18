import Foundation
import Kiwi

/// Kiwi, the Korean morphological analyzer (github.com/bab2min/Kiwi), reading whole sentences
/// so a form that could be several words gets the one the sentence means (S-037).
/// Kkul keeps its own rules as the default; Kiwi is the reader people can pick.
public final class KiwiAnalyzer: @unchecked Sendable {
    /// One piece of an analysis: its form (a stem for verbs: 가 for 갔어요), its Sejong tag
    /// (VV, NNG, JKS…), and where it sits in the text, in UTF-16 units.
    public struct Morpheme: Hashable, Sendable {
        public let form: String
        public let tag: String
        public let offset: Int
        public let length: Int
        /// Which eojeol (space-separated chunk) of the sentence it belongs to.
        public let word: Int
    }

    public enum Failure: LocalizedError {
        case cantLoad(String)
        public var errorDescription: String? {
            if case .cantLoad(let reason) = self { return "Kiwi couldn't load its model. \(reason)" }
            return nil
        }
    }

    private let handle: kiwi_h
    private let lock = NSLock()

    /// Loads the model folder (with sj.morph, cong.mdl…). Takes about a second.
    public init(modelFolder: URL, modelType: Int32 = 0) throws {
        let options = Int32(KIWI_BUILD_DEFAULT) | modelType
        guard let handle = kiwi_init(modelFolder.path, 1, options, 0) else {
            throw Failure.cantLoad(kiwi_error().map { String(cString: $0) } ?? "")
        }
        self.handle = handle
    }

    deinit { kiwi_close(handle) }

    /// The best analysis of a text.
    public func analyze(_ text: String) -> [Morpheme] {
        guard !text.isEmpty else { return [] }
        lock.lock()
        defer { lock.unlock() }
        let units = Array(text.utf16) + [0]
        var option = kiwi_analyze_option_t()
        option.match_options = Int32(KIWI_MATCH_ALL_WITH_NORMALIZING)
        option.blocklist = nil
        option.open_ending = 0
        option.allowed_dialects = 0
        option.dialect_cost = 3
        option.typo_transformer = nil
        option.typo_threshold = 2.5
        let result = units.withUnsafeBufferPointer { kiwi_analyze_w(handle, $0.baseAddress, 1, option, nil) }
        guard let result else { return [] }
        defer { kiwi_res_close(result) }
        guard kiwi_res_size(result) > 0 else { return [] }
        let count = kiwi_res_word_num(result, 0)
        return (0..<count).compactMap { index in
            guard let form = kiwi_res_form(result, 0, index), let tag = kiwi_res_tag(result, 0, index) else { return nil }
            return Morpheme(form: String(cString: form), tag: String(cString: tag),
                            offset: Int(kiwi_res_position(result, 0, index)), length: Int(kiwi_res_length(result, 0, index)),
                            word: Int(kiwi_res_word_position(result, 0, index)))
        }
    }

    /// The dictionary words the morphemes of one chunk stand for, in reading order. At each
    /// morpheme the most specific form that `exists` (in the dictionaries) wins:
    /// 공부 + 하 → 공부하다 (else 공부); 편의 + 점 → 편의점 (else each); 가 (VV) → 가다.
    /// Particles, endings and suffixes are grammar and left out.
    public static func words(_ morphemes: [Morpheme], exists: (String) -> Bool) -> [String] {
        var words: [String] = []
        var index = 0
        func add(_ word: String) { if !words.contains(word) { words.append(word) } }
        while index < morphemes.count {
            let morpheme = morphemes[index]
            let tag = baseTag(morpheme.tag)
            let next = index + 1 < morphemes.count ? morphemes[index + 1] : nil
            let nextTag = next.map { baseTag($0.tag) } ?? ""
            let touching = next.map { $0.offset == morpheme.offset + morpheme.length } ?? false
            var options: [(word: String, length: Int)] = []
            switch tag {
            case "NNG", "NNP", "XR", "MAG":
                if ["XSV", "XSA"].contains(nextTag), let next { options.append((morpheme.form + next.form + "다", 2)) }
                if ["NNG", "NNP"].contains(tag), ["NNG", "NNP", "XSN"].contains(nextTag), touching, let next {
                    options.append((morpheme.form + next.form, 2))
                }
                if tag != "XR" { options.append((morpheme.form, 1)) }
            case "VV", "VA", "VX":
                options.append((morpheme.form + "다", 1))
            case "NNB", "NR", "NP", "MAJ", "MM", "IC":
                options.append((morpheme.form, 1))
            default:
                break
            }
            if let pick = options.first(where: { exists($0.word) }) {
                add(pick.word)
                index += pick.length
            } else {
                index += 1
            }
        }
        return words
    }

    /// The tag without Kiwi's irregular-conjugation mark (VV-I, VA-R → VV, VA).
    static func baseTag(_ tag: String) -> String { String(tag.prefix { $0 != "-" }) }
}
