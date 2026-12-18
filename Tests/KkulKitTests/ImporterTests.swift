import Foundation
import Testing
@testable import KkulKit

/// Builds small Yomichan zips in a temporary folder and imports them.
struct ImporterTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "kkul-fixtures-\(UUID().uuidString)")

    func makeZip(_ name: String, files: [String: String]) throws -> URL {
        let dir = folder.appending(path: name + "-src")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for (file, contents) in files { try contents.write(to: dir.appending(path: file), atomically: true, encoding: .utf8) }
        let zip = folder.appending(path: name + ".zip")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.arguments = ["-qr", zip.path, "."]
        process.currentDirectoryURL = dir
        try process.run()
        process.waitUntilExit()
        return zip
    }

    func makeStore() throws -> DictionaryStore {
        try DictionaryStore(url: folder.appending(path: "dict.sqlite"))
    }

    static let terms = """
        [["가꾸다","가꾸다","동사 중급","",800,["가꾸다","cultivate; grow","adorn; make oneself up"],4,"중급"],
         ["먹다","먹따","동사 초급","",800,["먹다","eat; have"],1,"초급"],
         ["먹었","","동사 초급","",0,["먹다","eat"],2,""],
         ["학교","","명사 초급","",0,["school"],3,"초급"],
         ["親家","","명사","",0,["in-laws"],5,""],
         ["에서","","조사","",0,["A postpositional particle."],6,""]]
        """

    @Test func importsTerms() throws {
        let store = try makeStore()
        let zip = try makeZip("krdict", files: ["index.json": #"{"title":"KRDICT","format":3,"revision":"r1"}"#,
                                                "term_bank_1.json": Self.terms])
        var fractions: [Double] = []
        let info = try YomichanImporter(store: store).importZip(at: zip) { fractions.append($0.fraction) }
        #expect(info.title == "KRDICT")
        #expect(info.kind == .translations)
        #expect(info.entryCount == 5) // 親家 isn't Hangul
        #expect(fractions.last == 1)
        let eat = try #require(try store.entries(lemma: "먹다").first)
        #expect(eat.senses == ["eat; have"])        // headword copy dropped
        #expect(eat.level == "초급")
        #expect(eat.partOfSpeech == "동사")
        let form = try #require(try store.entries(jamo: Hangul.disassemble("먹었")).first)
        #expect(form.isFormOfOtherWord && form.lemma == "먹다")
        #expect(try store.entries(lemma: "학교").first?.senses == ["school"])
    }

    @Test func importsFrequencyAndPronunciation() throws {
        let store = try makeStore()
        let freq = try makeZip("freq", files: [
            "index.json": #"{"title":"CC100","format":3,"revision":"f1","frequencyMode":"rank-based"}"#,
            "term_meta_bank_1.json": #"[["하다","freq",{"value":1,"displayValue":"1"}],["먹다","freq",285],["학교","freq",{"reading":"학교","frequency":{"value":306}}]]"#,
        ])
        let pron = try makeZip("pron", files: [
            "index.json": #"{"title":"발음","format":3,"revision":"p1"}"#,
            "term_meta_bank_1.json": #"[["먹다","ipa",{"reading":"먹다","transcriptions":[{"ipa":"먹따"}]}]]"#,
        ])
        let importer = YomichanImporter(store: store)
        #expect(try importer.importZip(at: freq).kind == .frequency)
        #expect(try importer.importZip(at: pron).kind == .pronunciation)
        #expect(try store.frequencyRank("먹다") == 285)
        #expect(try store.frequencyRank("학교") == 306)
        #expect(try store.pronunciation("먹다") == "먹따")
    }

    @Test func rejectsBadZips() throws {
        let store = try makeStore()
        let importer = YomichanImporter(store: store)
        let notZip = folder.appending(path: "notes.zip")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try "hello".write(to: notZip, atomically: true, encoding: .utf8)
        #expect(throws: DictionaryError.notAZip("notes.zip")) { try importer.importZip(at: notZip) }

        let noIndex = try makeZip("noindex", files: ["term_bank_1.json": Self.terms])
        #expect(throws: DictionaryError.notYomichan("noindex.zip")) { try importer.importZip(at: noIndex) }

        let broken = try makeZip("broken", files: ["index.json": #"{"title":"Broken","revision":"1"}"#,
                                                   "term_bank_1.json": "[[\"먹다\","])
        #expect(throws: DictionaryError.brokenFile("broken.zip", "term_bank_1.json")) { try importer.importZip(at: broken) }
        #expect(try store.dictionaries().isEmpty) // nothing half-imported
        #expect(try store.entries(jamo: Hangul.disassemble("먹다")).isEmpty)
    }

    @Test func refusesDuplicates() throws {
        let store = try makeStore()
        let zip = try makeZip("krdict", files: ["index.json": #"{"title":"KRDICT","format":3,"revision":"r1"}"#,
                                                "term_bank_1.json": Self.terms])
        let importer = YomichanImporter(store: store)
        try importer.importZip(at: zip)
        #expect(throws: DictionaryError.alreadyImported("KRDICT")) { try importer.importZip(at: zip) }
        #expect(try store.dictionaries().count == 1)
    }

    @Test func turningOffHidesWords() throws {
        let store = try makeStore()
        let zip = try makeZip("krdict", files: ["index.json": #"{"title":"KRDICT","format":3,"revision":"r1"}"#,
                                                "term_bank_1.json": Self.terms])
        let info = try YomichanImporter(store: store).importZip(at: zip)
        let finder = WordFinder(store: store)
        #expect(try finder.find(in: "학교에서 먹었어요").words.map(\.korean) == ["학교", "먹다"])
        try store.setEnabled(false, id: info.id)
        #expect(try finder.find(in: "학교에서").words.isEmpty)
        try store.remove(id: info.id)
        #expect(try store.dictionaries().isEmpty)
    }
}

extension ImporterTests {
    @Test func bundleImportsTheKoreanOnes() throws {
        let korean = try makeZip("korean", files: ["index.json": #"{"title":"KRDICT","format":3,"revision":"r1"}"#,
                                                   "term_bank_1.json": Self.terms])
        let japanese = try makeZip("japanese", files: ["index.json": #"{"title":"JMdict","format":3,"revision":"j1"}"#,
                                                       "term_bank_1.json": #"[["食べる","たべる","v1","",0,["to eat"],1,""]]"#])
        let bundleDir = folder.appending(path: "bundle-src")
        try FileManager.default.createDirectory(at: bundleDir, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: korean, to: bundleDir.appending(path: "korean.zip"))
        try FileManager.default.copyItem(at: japanese, to: bundleDir.appending(path: "日本語.zip"))
        let bundle = folder.appending(path: "bundle.zip")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.arguments = ["-qr", bundle.path, "."]
        process.currentDirectoryURL = bundleDir
        try process.run()
        process.waitUntilExit()
        let store = try makeStore()
        let imported = try YomichanImporter(store: store).importAny(at: bundle)
        #expect(imported.map(\.title) == ["KRDICT"])
        #expect(imported.first?.language == "en")
    }

    @Test func dictionaryOrderDecidesTheTranslation() throws {
        let store = try makeStore()
        let first = try store.addDictionary(title: "A", revision: "1", kind: .translations, terms: [("학교", "명사", "초급", ["school"])])
        let second = try store.addDictionary(title: "B", revision: "1", kind: .translations, terms: [("학교", "명사", "초급", ["academy"])])
        #expect(try WordFinder(store: store).find(in: "학교").words.first?.senses.first == "school")
        try store.setOrder([second, first])
        #expect(try WordFinder(store: store).find(in: "학교").words.first?.senses.first == "academy")
    }

    @Test func detectsJapaneseTranslations() throws {
        let store = try makeStore()
        let zip = try makeZip("jp", files: [
            "index.json": #"{"title":"KRDICT JP","format":3,"revision":"jp1"}"#,
            "term_bank_1.json": #"[["자세","","명사","",1,["자세 [姿勢]\n1.しせい【姿勢】\n몸을 움직이거나 가누는 태도.\n体を動かしたり構えたりする態度。"],1,""]]"#,
        ])
        #expect(try YomichanImporter(store: store).importZip(at: zip).language == "ja")
    }
}

@Test func japaneseEquivalents() {
    #expect(WordFinder.japaneseEquivalents(["자세 [姿勢]", "1.しせい【姿勢】", "몸을 움직이거나 가누는 태도.", "体を動かしたり構えたりする態度。",
                                            "2.しせい【姿勢】", "어떤 일을 대하는 마음가짐.", "物事に対する心構え。"]) == ["しせい【姿勢】", "しせい【姿勢】"])
    #expect(WordFinder.japaneseEquivalents(["가- [假]", "かり【仮」", "‘가짜의’ 또는 ‘임시의’의 뜻을 더하는 접두사.", "「偽物の」"]) == ["かり【仮」"])
    #expect(WordFinder.japaneseEquivalents(["-가 [哥]", "(対訳語無し)", "‘그 성을 가진 사람’"]) == [])
}

@Test("Disassemble Hangul", arguments: [
    ("먹다", "ㅁㅓㄱㄷㅏ"), ("관", "ㄱㅗㅏㄴ"), ("없다", "ㅇㅓㅂㅅㄷㅏ"), ("의", "ㅇㅡㅣ"), ("ㅘ", "ㅗㅏ"), ("a먹", "aㅁㅓㄱ"),
])
func disassembles(_ input: String, expected: String) {
    #expect(Hangul.disassemble(input) == expected)
}

@Test func sentencesAndChunks() {
    let srt = "1\n00:00:01,000 --> 00:00:02,000\n<i>안녕하세요!</i> 반가워요.\n\n2\n00:00:03,000 --> 00:00:04,000\n[음악]"
    #expect(WordFinder.sentences(in: srt) == ["안녕하세요!", "반가워요."])
    #expect(WordFinder.chunks(in: "<i>안녕하세요!</i> 반가워요.") == ["안녕하세요", "반가워요"])
}
