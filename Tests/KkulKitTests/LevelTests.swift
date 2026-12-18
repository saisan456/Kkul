import Testing
@testable import KkulKit

@Test("Level", arguments: [
    ("초급", nil, WordLevel.beginner), ("중급", 5, .intermediate), ("고급", 1, .advanced),
    ("", 3_000, .beginner), ("", 3_001, .intermediate), ("", 10_000, .intermediate), ("", 10_001, .advanced), ("", nil, .advanced),
] as [(String, Int?, WordLevel)])
func level(_ dictionaryLevel: String, rank: Int?, expected: WordLevel) {
    #expect(WordLevel(dictionaryLevel: dictionaryLevel, frequencyRank: rank) == expected)
}

@Test func deckNames() {
    #expect(WordLevel.allCases.map(\.deckName) == ["1 Beginner", "2 Intermediate", "3 Advanced"])
}

@Test("Short translation", arguments: [
    (["cultivate; grow", "adorn"], "cultivate"),
    (["eat; have; consume; take"], "eat"),
    (["(informal) be pretty"], "be pretty"),
    (["", "school"], "school"),
    (["A bound noun used to indicate the occasion or moment when someone is doing something."], "A bound noun used to indicate…"),
    (["supercalifragilisticexpialidocious-ness"], "supercalifragilisticexpialido…"),
    ([], ""),
])
func shortTranslation(_ senses: [String], expected: String) {
    let result = ShortTranslation.make(from: senses)
    #expect(result == expected)
    #expect(result.count <= ShortTranslation.maxLength)
}

@Test func koreanVoices() {
    #expect(SpeechAudio.koreanVoices().contains("Yuna"))
    #expect(SpeechAudio().fileName(for: "먹다") == SpeechAudio().fileName(for: "먹다"))
    #expect(SpeechAudio().fileName(for: "먹다") != SpeechAudio(voice: "Eddy").fileName(for: "먹다"))
}

@Test func subtitleFiles() {
    let srt = "1\r\n00:00:01,000 --> 00:00:02,500\r\n<i>안녕하세요!</i>\r\n\r\n2\r\n00:00:03,000 --> 00:00:04,000\r\n[음악]\r\n반가워요.\r\n"
    #expect(KoreanText.subtitleText(srt, fileExtension: "srt") == "안녕하세요!\n반가워요.")
    let vtt = "WEBVTT\n\n00:01.000 --> 00:02.000 align:start\n- 뭐 해?\n\nNOTE comment\n"
    #expect(KoreanText.subtitleText(vtt, fileExtension: "vtt") == "- 뭐 해?")
    let ass = "[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\nDialogue: 0,0:00:01.00,0:00:02.00,Default,,0,0,0,,{\\i1}밥 먹었어?{\\i0}\\N응, 먹었어."
    #expect(KoreanText.subtitleText(ass, fileExtension: "ass") == "밥 먹었어?\n응, 먹었어.")
    #expect(KoreanText.subtitleText("가사\n둘째 줄", fileExtension: "txt") == "가사\n둘째 줄")
}
