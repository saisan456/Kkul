import Foundation

/// Hangul helpers. Kkul compares words as disassembled compatibility jamo
/// (먹다 → ㅁㅓㄱㄷㅏ), the same form Yomitan's deinflection rules use.
public enum Hangul {
    private static let initials: [String] = "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ".map(String.init)
    private static let medials = ["ㅏ", "ㅐ", "ㅑ", "ㅒ", "ㅓ", "ㅔ", "ㅕ", "ㅖ", "ㅗ", "ㅗㅏ", "ㅗㅐ", "ㅗㅣ", "ㅛ", "ㅜ",
                                  "ㅜㅓ", "ㅜㅔ", "ㅜㅣ", "ㅠ", "ㅡ", "ㅡㅣ", "ㅣ"]
    private static let finals = ["", "ㄱ", "ㄲ", "ㄱㅅ", "ㄴ", "ㄴㅈ", "ㄴㅎ", "ㄷ", "ㄹ", "ㄹㄱ", "ㄹㅁ", "ㄹㅂ", "ㄹㅅ", "ㄹㅌ",
                                 "ㄹㅍ", "ㄹㅎ", "ㅁ", "ㅂ", "ㅂㅅ", "ㅅ", "ㅆ", "ㅇ", "ㅈ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ"]
    private static let compound: [Character: String] = [
        "ㅘ": "ㅗㅏ", "ㅙ": "ㅗㅐ", "ㅚ": "ㅗㅣ", "ㅝ": "ㅜㅓ", "ㅞ": "ㅜㅔ", "ㅟ": "ㅜㅣ", "ㅢ": "ㅡㅣ",
        "ㄳ": "ㄱㅅ", "ㄵ": "ㄴㅈ", "ㄶ": "ㄴㅎ", "ㄺ": "ㄹㄱ", "ㄻ": "ㄹㅁ", "ㄼ": "ㄹㅂ", "ㄽ": "ㄹㅅ",
        "ㄾ": "ㄹㅌ", "ㄿ": "ㄹㅍ", "ㅀ": "ㄹㅎ", "ㅄ": "ㅂㅅ",
    ]

    /// Splits syllables into compatibility jamo, with compound vowels and
    /// final consonant clusters split too (관 → ㄱㅗㅏㄴ). Other characters stay.
    public static func disassemble(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.unicodeScalars.count * 3)
        for ch in text.precomposedStringWithCanonicalMapping {
            if let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1, isSyllable(scalar) {
                let index = Int(scalar.value) - 0xAC00
                out += initials[index / 588]
                out += medials[(index % 588) / 28]
                out += finals[index % 28]
            } else {
                out += compound[ch] ?? String(ch)
            }
        }
        return out
    }

    public static func isSyllable(_ scalar: Unicode.Scalar) -> Bool {
        (0xAC00...0xD7A3).contains(scalar.value)
    }

    /// True when every character is a Hangul syllable or a space.
    public static func isAllSyllables(_ text: String) -> Bool {
        !text.isEmpty && text.unicodeScalars.allSatisfy { isSyllable($0) || $0 == " " }
    }
}
