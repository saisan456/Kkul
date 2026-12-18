import Foundation
import Testing
@testable import KkulKit
import Kiwi

/// Kiwi's model lives in Vendor/kiwi-model (tools/fetch-kiwi.sh --model). Skipped without it.
@Suite(.serialized) struct KiwiTests {
    static let model = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().appending(path: "Vendor/kiwi-model")
    static let available = FileManager.default.fileExists(atPath: model.appending(path: "sj.morph").path)
    nonisolated(unsafe) static var cached: KiwiAnalyzer?
    static func kiwi() throws -> KiwiAnalyzer {
        if let cached { return cached }
        let start = Date()
        let kiwi = try KiwiAnalyzer(modelFolder: model)
        print("Kiwi loaded in \(String(format: "%.2f", Date().timeIntervalSince(start))) s")
        cached = kiwi
        return kiwi
    }

    @Test(.enabled(if: available)) func readsWordsInContext() throws {
        let morphemes = try Self.kiwi().analyze("나는 하늘을 나는 새를 봤어")
        print(morphemes.map { "\($0.form)/\($0.tag)@\($0.offset)" }.joined(separator: " "))
        let second = morphemes.filter { $0.word == 2 }
        #expect(KiwiAnalyzer.words(second) { _ in true } != ["나"]) // a verb here, not the pronoun
        #expect(KiwiAnalyzer.words(morphemes.filter { $0.word == 0 }) { _ in true } == ["나"])
    }

    @Test(.enabled(if: available)) func joinsVerbMakingSuffixes() throws {
        let morphemes = try Self.kiwi().analyze("어제 한국어를 공부했어요")
        print(morphemes.map { "\($0.form)/\($0.tag)" }.joined(separator: " "))
        #expect(KiwiAnalyzer.words(morphemes.filter { $0.word == 2 }) { _ in true } == ["공부하다"])
        #expect(KiwiAnalyzer.words(morphemes.filter { $0.word == 2 }) { $0 == "공부" } == ["공부"])
    }
}

@Test(.enabled(if: KiwiTests.available)) func compareModelTypes() throws {
    for (name, type) in [("default", Int32(0)), ("cong", Int32(KIWI_BUILD_MODEL_TYPE_CONG)), ("largest", Int32(KIWI_BUILD_MODEL_TYPE_LARGEST))] {
        let start = Date()
        guard let kiwi = try? KiwiAnalyzer(modelFolder: KiwiTests.model, modelType: type) else { print("\(name): can't load"); continue }
        let loaded = Date().timeIntervalSince(start)
        let line = ["나는 하늘을 나는 새를 봤어", "오늘 친구랑 밥을 먹었는데 너무 맛있었어", "그 노래 들으면 아직도 눈물이 나"].map { sentence in
            kiwi.analyze(sentence).map { "\($0.form)/\($0.tag)" }.joined(separator: " ")
        }
        print("\(name) (\(String(format: "%.1f", loaded)) s): " + line.joined(separator: " | "))
    }
}

@Test(.enabled(if: KiwiTests.available)) func printTrickyAnalyses() throws {
    for sentence in ["커피를 사러 갔다", "그 집에 사는 사람을 알아요", "걔가 그랬어", "이 줄 길이가 얼마예요?", "그 영화를 보고 싶어요"] {
        print("KIWI " + (try KiwiTests.kiwi()).analyze(sentence).map { "\($0.form)/\($0.tag)" }.joined(separator: " "))
    }
}
