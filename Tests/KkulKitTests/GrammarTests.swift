import Foundation
import Testing
@testable import KkulKit

#if PRIVATE_COURSE
struct GrammarCatalogTests {
    let catalog = GrammarCatalog.beginner

    @Test func loadsWithUniqueIDsInVideoOrder() {
        let ids = catalog.points.map(\.id)
        #expect(Set(ids).count == ids.count, "duplicate ids: \(Dictionary(grouping: ids, by: { $0 }).filter { $1.count > 1 }.keys)")
        #expect(catalog.points.map(\.lesson) == catalog.points.map(\.lesson).sorted())
        #expect(catalog.points.count > 100)
    }

    @Test func everyVideoFrom10HasATitle() {
        for point in catalog.points { #expect(catalog.lessonTitles[point.lesson] != nil, "\(point.id) video \(point.lesson)") }
        let videos = Set(catalog.points.map(\.lesson))
        let missing = (10...100).filter { !videos.contains($0) }
        #expect(missing.isEmpty, "videos with no grammar point: \(missing)")
    }

    @Test func everyPointIsComplete() {
        for p in catalog.points {
            #expect(!p.title.isEmpty && !p.pattern.isEmpty && !p.meaning.isEmpty, "\(p.id)")
            #expect(!p.examples.isEmpty, "\(p.id) has no examples")
            #expect(p.examples.allSatisfy { !$0.ko.isEmpty && !$0.en.isEmpty }, "\(p.id)")
        }
    }

    @Test func relatedPointsExist() {
        let ids = Set(catalog.points.map(\.id))
        for p in catalog.points {
            for r in p.related { #expect(ids.contains(r), "\(p.id) → \(r)") }
        }
    }

    @Test func searchFindsByTitlePatternKoreanAndEnglish() {
        #expect(catalog.search("수 있").contains { $0.id == "can-cant" })
        #expect(catalog.search("can").contains { $0.id == "can-cant" })
        #expect(catalog.search("because").contains { $0.id == "because-ttaemune" })
        #expect(catalog.search("しか").contains { $0.id == "only-bakke" })
        #expect(catalog.search("").count == catalog.points.count)
    }
}

struct GrammarDetectorTests {
    let catalog = GrammarCatalog.beginner

    @Test func everyDetectorCompiles() throws {
        for p in catalog.points {
            for pattern in p.detect {
                #expect(throws: Never.self, "\(p.id): \(pattern)") { _ = try GrammarPattern.compile(pattern) }
            }
        }
    }

    @Test func everyExampleIsFoundByItsPoint() throws {
        let finder = try GrammarFinder(catalog: catalog)
        var misses: [String] = []
        for p in catalog.points where !p.detect.isEmpty {
            for example in p.examples where !finder.find(in: example.ko).contains(where: { $0.pointID == p.id }) {
                misses.append("\(p.id): \(example.ko)")
            }
        }
        #expect(misses.isEmpty, "\(misses.count) examples not found:\n\(misses.joined(separator: "\n"))")
    }

    func ids(_ text: String) throws -> Set<String> {
        Set(try GrammarFinder(catalog: catalog).find(in: text).map(\.pointID))
    }

    @Test func matchesInsideSyllables() throws {
        #expect(try ids("갈 수 있어요.").contains("can-cant"))
        #expect(try ids("먹을 수 없어요.").contains("can-cant"))
        #expect(try ids("제가 할게요.").contains("promise-lgeyo"))
        #expect(try ids("김치를 먹어 봤어요.").contains("try-a-boda"))
        #expect(try ids("어제 친구를 만났어요.").contains("past-tense"))
    }

    @Test func skipsFalseFriends() throws {
        #expect(try !ids("친구를 만나요.").contains("only-man"))
        #expect(try !ids("하지만 바빠요.").contains("only-man"))
        #expect(try !ids("수영을 좋아해요.").contains("can-cant"))
        #expect(try !ids("시간이 있어요.").contains("past-tense"))
        #expect(try !ids("라면을 먹어요.").contains("if-myeon"))
        #expect(try !ids("여러 가지가 있어요.").contains("go-to-do-reo"))
        #expect(try !ids("사랑해요.").contains("and-nouns"))
    }

    @Test func reportsTheSentenceAndWords() throws {
        let matches = try GrammarFinder(catalog: catalog).find(in: "안녕하세요. 저는 한국에 갈 수 있어요!")
        let can = try #require(matches.first { $0.pointID == "can-cant" })
        #expect(can.sentence == "저는 한국에 갈 수 있어요!")
        #expect(can.excerpt == "갈 수 있어요")
    }

}

struct GrammarNoteTypeTests {
    @Test func addsGrammarNotesIntoTheGrammarDeck() async throws {
        let fake = FakeAnki()
        let catalog = GrammarCatalog.beginner
        let point = try #require(catalog.point("can-cant"))
        let results = try await GrammarNoteType.add([point], catalog: catalog, deck: "Korean::Kkul::Grammar", to: fake.client())
        #expect((try? results["can-cant"]?.get()) != nil)
        #expect(fake.models[GrammarNoteType.name] == GrammarNoteType.fields)
        #expect(fake.decks.contains("Korean::Kkul::Grammar"))
        let note = try #require(fake.notes.first)
        #expect(note.deck == "Korean::Kkul::Grammar")
        #expect(note.tags == ["kkul", "kkul::grammar", "kkul::video-29"])
        #expect(note.fields["Pattern"] == "Verb stem + (으)ㄹ 수 있다 / 없다")
        let source = "\(CourseNames.shortName) · Video 29 · Can and Can"
        #expect(note.fields["Source"] == source + "&#x27;t" || note.fields["Source"] == source + "'t")
        #expect(note.fields["Examples"]?.contains("먹을 수 있어요.") == true)
        #expect(note.fields["Forms"]?.hasPrefix("<ul><li>") == true)
    }
}

#endif

struct GrammarPatternTests {
    @Test func patternsExpandToDecomposedHangul() throws {
        #expect(try GrammarPattern.expand("{ㄹ}") == "\u{11AF}")
        #expect(try GrammarPattern.compile("저이?야").firstMatch(in: "저야".decomposedStringWithCanonicalMapping,
                                                              range: NSRange(location: 0, length: 4)) != nil)
        #expect(throws: GrammarPattern.Failure.unknownToken("X")) { try GrammarPattern.expand("{X}") }
    }
}

struct GrammarNoteTypeSearchTests {
    @Test func ankiSearchFindsKkulGrammarNotesByID() {
        #expect(GrammarNoteType.search(ids: ["nikl-42", "nikl-113"])
                == "\"note:Kkul Grammar\" (\"GrammarID:nikl-42\" OR \"GrammarID:nikl-113\")")
        // Anything that could break out of the search is dropped.
        #expect(GrammarNoteType.search(ids: ["a\" OR deck:*"]) == "\"note:Kkul Grammar\" ()")
    }

    @Test func addsOfficialNotesTaggedWithTheirLevel() async throws {
        let fake = FakeAnki()
        let catalog = GrammarCatalog.official
        let point = try #require(catalog.point("nikl-42"))
        let results = try await GrammarNoteType.add([point], catalog: catalog, deck: "Korean::Kkul::Grammar", to: fake.client())
        #expect((try? results["nikl-42"]?.get()) != nil)
        let note = try #require(fake.notes.first)
        #expect(note.tags == ["kkul", "kkul::grammar", "kkul::nikl-level-1"])
        #expect(note.fields["Source"] == "NIKL Level 1 · #42 · 표현")
        #expect(note.fields["GrammarID"] == "nikl-42")
    }
}

struct OfficialGrammarTests {
    let catalog = GrammarCatalog.official

    @Test func hasAllOfNIKLsItemsInLevelOrder() {
        #expect(catalog.points.count == 336)
        let counts = Dictionary(grouping: catalog.points, by: { $0.official!.level }).mapValues(\.count)
        #expect(counts == [1: 45, 2: 45, 3: 67, 4: 67, 5: 56, 6: 56])
        let levels = catalog.points.map { $0.official!.level }
        #expect(levels == levels.sorted())
        #expect(catalog.point("nikl-42")?.official?.form == "-을 수 있다")
        #expect(catalog.lessonName(catalog.point("nikl-1")!.lesson) == "Level 1 · Particles")
    }

    @Test func everyItemIsWritten() {
        let missing = catalog.points.filter { $0.meaning.isEmpty || $0.examples.isEmpty }.map { $0.official!.number }
        #expect(missing.isEmpty, "\(missing.count) items without meaning or examples: \(missing)")
    }

    /// "video", plus the words in Private/leak-words.txt (the private course's names), when that file is there.
    private var leakPattern: String {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Private/leak-words.txt").standardizedFileURL
        let words = ((try? String(contentsOf: file, encoding: .utf8)) ?? "")
            .split(whereSeparator: \.isNewline).map { NSRegularExpression.escapedPattern(for: String($0)) }
        return ([#"\bvideo\b"#] + words).joined(separator: "|")
    }

    /// Every item has its own full page: nothing borrowed, no pointers to a course's videos.
    @Test func everyItemStandsAlone() {
        for p in catalog.points {
            #expect(!p.title.isEmpty && !p.pattern.isEmpty && !p.meaning.isEmpty && !p.forms.isEmpty, "\(p.id)")
            #expect(p.examples.allSatisfy { !$0.ko.isEmpty && !$0.en.isEmpty }, "\(p.id)")
            let text = ([p.title, p.pattern, p.meaning, p.japanese ?? ""] + p.forms + p.notes
                        + p.examples.flatMap { [$0.ko, $0.en] }).joined(separator: "\n")
            #expect(text.range(of: leakPattern, options: [.regularExpression, .caseInsensitive]) == nil, "\(p.id)")
        }
    }

    #if PRIVATE_COURSE
    @Test func sameAsPointsExistAndShareTheirMark() {
        for p in catalog.points {
            if let same = p.sameAs { #expect(GrammarCatalog.beginner.point(same) != nil, "\(p.id) → \(same)") }
        }
        #expect(catalog.point("nikl-42")?.markID == "can-cant")
        #expect(catalog.point("nikl-3")?.markID == "nikl-3")
    }
    #else
    @Test func everyItemKeepsItsOwnMark() {
        #expect(catalog.points.allSatisfy { $0.sameAs == nil && $0.markID == $0.id })
    }
    #endif

    @Test func relatedItemsExist() {
        let ids = Set(catalog.points.map(\.id))
        for p in catalog.points { for r in p.related { #expect(ids.contains(r), "\(p.id) → \(r)") } }
    }

    @Test func everyDetectorCompilesAndFindsItsExamples() throws {
        let finder = try GrammarFinder(catalog: catalog)
        var misses: [String] = []
        for p in catalog.points where !p.detect.isEmpty {
            for e in p.examples where !finder.find(in: e.ko).contains(where: { $0.pointID == p.id }) {
                misses.append("\(p.official!.number) \(p.id): \(e.ko)")
            }
        }
        #expect(misses.isEmpty, "\(misses.count) examples not found:\n\(misses.joined(separator: "\n"))")
    }
}
