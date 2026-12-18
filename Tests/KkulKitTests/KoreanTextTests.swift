import Testing
@testable import KkulKit

@Test("Clean text", arguments: [
    ("먹다", "먹다"),
    ("  먹었어요   맛있어요 \n", "먹었어요 맛있어요"),
    ("\u{1106}\u{1165}\u{11A8}\u{1103}\u{1161}", "먹다"), // decomposed jamo → NFC
    ("   ", ""),
])
func cleans(_ input: String, expected: String) {
    #expect(KoreanText.clean(input) == expected)
}
