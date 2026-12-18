import Foundation
import Testing
@testable import KkulKit

/// The rules against Kiwi on tricky words in real sentences (S-037): ambiguous forms, irregular
/// verbs, missing spaces, casual speech. Uses the real dictionaries (read only) and Kiwi's model;
/// skipped without them. Prints a table and both scores; fails only if Kiwi reads fewer right.
@Suite(.serialized) struct KiwiComparisonTests {
    /// (sentence, the chunk to check, which occurrence of it, the word it should be read as)
    static let cases: [(String, String, Int, String)] = [
        ("나는 하늘을 나는 새를 봤어", "나는", 1, "날다"),
        ("저는 학생이에요", "학생이에요", 0, "학생"),
        ("이 사과는 정말 달아요", "달아요", 0, "달다"),
        ("문을 닫아 주세요", "닫아", 0, "닫다"),
        ("날씨가 추워서 집에 있었어요", "추워서", 0, "춥다"),
        ("음악을 들으면서 걸었어요", "들으면서", 0, "듣다"),
        ("음악을 들으면서 걸었어요", "걸었어요", 0, "걷다"),
        ("벽에 그림을 걸었어요", "걸었어요", 0, "걸다"),
        ("어제 친구를 만났는데 너무 반가웠어", "반가웠어", 0, "반갑다"),
        ("그 사람이 누군지 몰라요", "몰라요", 0, "모르다"),
        ("우리 집에 놀러 와", "와", 0, "오다"),
        ("배가 고파서 라면을 끓였어요", "고파서", 0, "고프다"),
        ("배가 고파서 라면을 끓였어요", "끓였어요", 0, "끓이다"),
        ("배를 타고 섬에 갔어요", "배를", 0, "배"),
        ("그는 키가 커서 농구를 잘해", "커서", 0, "크다"),
        ("그는 키가 커서 농구를 잘해", "잘해", 0, "잘하다"),
        ("감기가 빨리 나아서 다행이에요", "나아서", 0, "낫다"),
        ("밥을 지어 먹었어요", "지어", 0, "짓다"),
        ("물이 너무 뜨거워", "뜨거워", 0, "뜨겁다"),
        ("여기서 기다려 줄래?", "기다려", 0, "기다리다"),
        ("지금 뭐 해?", "해", 0, "하다"),
        ("걔가 그랬어", "그랬어", 0, "그러다"),
        ("전화를 걸어 주세요", "걸어", 0, "걸다"),
        ("그 영화를 보고 싶어요", "싶어요", 0, "싶다"),
        ("열심히 공부했지만 시험이 어려웠어", "공부했지만", 0, "공부하다"),
        ("열심히 공부했지만 시험이 어려웠어", "어려웠어", 0, "어렵다"),
        ("이 옷이 나한테 어울려?", "어울려", 0, "어울리다"),
        ("비가 와서 우산을 썼어요", "썼어요", 0, "쓰다"),
        ("모자를 쓰고 밖으로 나갔어요", "나갔어요", 0, "나가다"),
        ("요즘 잠이 안 와", "와", 0, "오다"),
        ("그렇게 말하면 안 돼", "돼", 0, "되다"),
        ("사진을 찍어 줄 수 있어요?", "찍어", 0, "찍다"),
        ("이 길로 쭉 가면 돼요", "가면", 0, "가다"),
        ("가면을 쓰고 춤을 췄어", "가면을", 0, "가면"),
        ("가면을 쓰고 춤을 췄어", "췄어", 0, "추다"),
        ("눈이 와서 길이 미끄러워요", "미끄러워요", 0, "미끄럽다"),
        ("다리가 아파서 못 걷겠어", "걷겠어", 0, "걷다"),
        ("다리가 아파서 못 걷겠어", "아파서", 0, "아프다"),
        ("한강 다리를 건넜어요", "건넜어요", 0, "건너다"),
        ("이제 감기가 다 나았어", "나았어", 0, "낫다"),
        ("소리가 나서 깜짝 놀랐어", "나서", 0, "나다"),
        ("학교에 가는 길이에요", "길이에요", 0, "길"),
        ("이 줄 길이가 얼마예요?", "길이가", 0, "길이"),
        ("차 한 잔 마실래요?", "마실래요", 0, "마시다"),
        ("제가 할게요", "할게요", 0, "하다"),
        ("그녀가 웃으니까 나도 웃었다", "웃으니까", 0, "웃다"),
        ("커피를 사러 갔다", "사러", 0, "사다"),
        ("그 집에 사는 사람을 알아요", "사는", 0, "살다"),
        ("새 신발을 샀어", "샀어", 0, "사다"),
        ("이거진짜맛있다", "이거진짜맛있다", 0, "맛있다"),
        ("나보고싶었어?", "나보고싶었어", 0, "보다"),
        ("오늘날씨진짜좋다", "오늘날씨진짜좋다", 0, "날씨"),
        ("친구랑 편의점 갔다왔어", "갔다왔어", 0, "가다"),
        ("그 노래 들으면 아직도 눈물이 나", "들으면", 0, "듣다"),
        ("저 사람 진짜 웃기다", "웃기다", 0, "웃기다"),
    ]

    @Test(.enabled(if: RealDictionaryTests.available && KiwiTests.available)) func rulesAgainstKiwi() throws {
        let store = try RealDictionaryTests.store()
        let rules = WordFinder(store: store)
        let kiwi = WordFinder(store: store, kiwi: try KiwiTests.kiwi())
        var ruleScore = 0, kiwiScore = 0
        var lines: [String] = []
        for (sentence, chunk, occurrence, expected) in Self.cases {
            let read: (WordFinder) throws -> [String] = { finder in
                guard let range = WordFinder.chunkRanges(in: sentence).filter({ $0.0 == chunk }).dropFirst(occurrence).first?.1 else { return [] }
                if let analyzer = finder.kiwi {
                    return try finder.analyze(chunk, kiwi: analyzer.analyze(sentence).filter { range.contains($0.offset) }).map(\.lemma)
                }
                return try finder.analyze(chunk).map(\.lemma)
            }
            let byRules = try read(rules), byKiwi = try read(kiwi)
            // A missing-space chunk holds several words: right when the expected one is among them.
            let ruleRight = byRules.first == expected || (chunk.count >= 6 && byRules.contains(expected))
            let kiwiRight = byKiwi.first == expected || (chunk.count >= 6 && byKiwi.contains(expected))
            if ruleRight { ruleScore += 1 }
            if kiwiRight { kiwiScore += 1 }
            lines.append("\(ruleRight ? "✓" : "✗") \(kiwiRight ? "✓" : "✗")  \(chunk) → \(expected)   rules: \(byRules.joined(separator: ", "))   kiwi: \(byKiwi.joined(separator: ", "))")
        }
        print("COMPARISON rules ✓ | kiwi ✓")
        lines.forEach { print("COMPARISON " + $0) }
        print("COMPARISON score: rules \(ruleScore)/\(Self.cases.count), kiwi \(kiwiScore)/\(Self.cases.count)")
        #expect(kiwiScore >= ruleScore)
    }
}
