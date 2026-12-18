import Foundation
import Testing
@testable import KkulKit

/// Runs against the user's real Yomichan dictionaries when they exist
/// (read only, imported into a temporary store). Skipped elsewhere.
/// To try other dictionaries (say, a new build from tools/build-dictionaries.py), set
/// KKUL_TEST_DICTIONARIES to their zips, comma separated, in import order (Japanese first).
@Suite(.serialized) struct RealDictionaryTests {
    static let folder = URL(fileURLWithPath: NSHomeDirectory())
        .appending(path: "Documents/Yomichan/Yomichan Dictionaries/Korean")
    static let zips: [URL] = ProcessInfo.processInfo.environment["KKUL_TEST_DICTIONARIES"].map {
        $0.split(separator: ",").map { URL(fileURLWithPath: String($0)) }
    } ?? ["krdict-kr-jp.zip", "krdict_v2.zip", "Frequency.CC100.Korean.zip", "ipa.zip"].map { folder.appending(path: $0) }
    static let available = zips.allSatisfy { FileManager.default.fileExists(atPath: $0.path) }

    nonisolated(unsafe) static var cached: DictionaryStore?

    static func store() throws -> DictionaryStore {
        if let cached { return cached }
        let url = FileManager.default.temporaryDirectory.appending(path: "kkul-real-\(UUID().uuidString).sqlite")
        let store = try DictionaryStore(url: url)
        let importer = YomichanImporter(store: store)
        // KRDICT JP first, like the user did: English must still win.
        for zip in zips {
            let start = Date()
            let info = try importer.importZip(at: zip)
            print("imported \(info.title): \(info.entryCount) entries in \(String(format: "%.1f", Date().timeIntervalSince(start))) s")
        }
        cached = store
        return store
    }

    @Test(.enabled(if: available)) func importCounts() throws {
        let dictionaries = try Self.store().dictionaries()
        #expect(dictionaries.map(\.kind) == [.translations, .translations, .frequency, .pronunciation])
        #expect(dictionaries.map(\.language) == ["ja", "en", "", ""])
        // 117 entries are not written in Hangul. Only the owner's own file has this count.
        if ProcessInfo.processInfo.environment["KKUL_TEST_DICTIONARIES"] == nil { #expect(dictionaries[1].entryCount == 142_789) }
    }

    @Test(.enabled(if: available), arguments: [
        ("먹었어요", "먹다"), ("갔는데", "가다"), ("예뻐요", "예쁘다"), ("학교에서", "학교"), ("친구들이랑", "친구"),
        ("공부했습니다", "공부하다"), ("추워서", "춥다"), ("몰라", "모르다"), ("했어", "하다"), ("나는", "나"),
        ("아름다운", "아름답다"), ("없어요", "없다"), ("학생이에요", "학생"), ("사랑해", "사랑하다"), ("날을", "날"), ("함께", "함께"), ("참", "참"), ("가는", "가다"), ("저는", "저"), ("아직도", "아직"), ("일", "일"), ("받았거든요", "받다"), ("그래서", "그래서"), ("많이", "많이"),
    ])
    func dictionaryForm(_ text: String, expected: String) throws {
        let result = try WordFinder(store: Self.store()).find(in: text)
        #expect(result.words.first?.korean == expected, "\(text) → \(result.words.map(\.korean))")
    }

    @Test(.enabled(if: available)) func englishFirstJapaneseSecond() throws {
        let words = try WordFinder(store: Self.store()).find(in: "반듯한 자세가 흐트러진대도 투명한 창가에").words
        let posture = try #require(words.first { $0.korean == "자세" })
        #expect(posture.senses.first?.hasPrefix("posture") == true, "\(posture.senses)")
        #expect(posture.japanese == ["しせい【姿勢】"], "\(posture.japanese)")
        #expect(words.allSatisfy { !($0.senses.first ?? "").unicodeScalars.contains(where: Hangul.isSyllable) },
                "\(words.map { "\($0.korean): \($0.senses.first ?? "")" })")
    }

    @Test(.enabled(if: available)) func japaneseBundleIsTurnedDown() throws {
        let bundle = Self.folder.appending(path: "Yomichan Dictionaries.zip")
        guard FileManager.default.fileExists(atPath: bundle.path) else { return }
        let store = try DictionaryStore(url: FileManager.default.temporaryDirectory.appending(path: "kkul-bundle-\(UUID().uuidString).sqlite"))
        let start = Date()
        #expect {
            try YomichanImporter(store: store).importAny(at: bundle)
        } throws: { error in
            guard case DictionaryError.bundleWithoutKorean(_, let titles) = error else { return false }
            return titles.count == 11 && titles.contains("JMdict (English)")
        }
        print("bundle checked in \(Date().timeIntervalSince(start)) s")
        #expect(try store.dictionaries().isEmpty)
    }

    @Test(.enabled(if: available)) func pronunciation() throws {
        let words = try WordFinder(store: Self.store()).find(in: "밥을 먹었어요. 칙칙한 날씨").words
        #expect(words.first { $0.korean == "먹다" }?.pronunciation == "먹따")
        #expect(words.first { $0.korean == "칙칙하다" }?.pronunciation == "칙치카다")
    }

    @Test(.enabled(if: available)) func ambiguousFormListsBoth() throws {
        let word = try #require(try WordFinder(store: Self.store()).find(in: "들었어").words.first)
        #expect(Set([word.korean] + word.alternatives).isSuperset(of: ["듣다", "들다"]))
    }

    @Test(.enabled(if: available)) func songIsFast() throws {
        let line = "너를 처음 만났던 그 날을 기억해요 하늘이 참 예뻤어요 우리 함께 걸었던 길을 아직도 잊지 못해요\n"
        var text = ""
        for i in 0..<200 { text += "\(i + 1)\n00:00:0\(i % 10),000 --> 00:00:0\(i % 10),500\n" + line }
        let store = try Self.store()
        let start = Date()
        let result = try WordFinder(store: store).find(in: text)
        let seconds = Date().timeIntervalSince(start)
        print("song: \(result.words.map(\.korean)) unknown: \(result.notInDictionary) in \(seconds) s")
        #expect(seconds < 1)
        #expect(Set(result.words.map(\.korean)).isSuperset(of: ["기억하다", "날", "참", "함께", "아직", "잊다"]))
    }
}
