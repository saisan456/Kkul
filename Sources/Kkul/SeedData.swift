import Foundation
import KkulKit
import SwiftData

/// Sample data for snapshots: APP_SEED=1 with APP_STORE in /tmp fills an empty
/// store with a session of found words (every level, short and long text)
/// and the user's kind of dictionaries. Seed only what a person can create in the app.
@MainActor
enum SeedData {
    static func insertIfRequested(into model: AppModel) {
        guard ProcessInfo.processInfo.environment["APP_SEED"] == "1" else { return }
        guard Store.isOverridden else {
            print("APP_SEED ignored: APP_STORE must be a file in /tmp")
            return
        }
        let context = model.container.mainContext
        seedDictionaries(model.library)
        guard ((try? context.fetchCount(FetchDescriptor<MiningSession>())) ?? 0) == 0 else { return }
        let text = """
            오늘은 날씨가 너무 좋아서 친구랑 한강에 갔어요.
            우리는 편의점에서 라면을 사 먹었는데 정말 맛있었어요.
            그래서 이렇게 밖에 나와서 바람을 쐬니까 기분이 훨씬 나아졌어요.
            너를 처음 만났던 그 날의 그리움이 아직도 아련해요.
            """
        // Grammar marks someone partway through the course would have (S-024).
        #if PRIVATE_COURSE
        let known = ["hello-goodbye", "introduce-yourself", "thanks", "want-to-go-sipda", "object-marker", "topic-marker", "subject-marker"]
        let learning = ["can-cant", "past-tense"]
        #else
        let known = ["nikl-1", "nikl-5", "nikl-7", "nikl-38"], learning = ["nikl-42", "nikl-21"]
        #endif
        for id in known {
            let mark = GrammarMark(pointID: id)
            mark.grammarStatus = .known
            context.insert(mark)
        }
        for id in learning {
            let mark = GrammarMark(pointID: id)
            mark.grammarStatus = .learning
            context.insert(mark)
        }
        let session = MiningSession(text: text)
        session.notInDictionaryText = "뭐래\n헐"
        context.insert(session)
        let samples: [(String, String, [String], String, String)] = [
            ("날씨", "날씨가", ["weather"], "초급", "오늘은 날씨가 너무 좋아서 친구랑 한강에 갔어요."),
            ("친구", "친구랑", ["friend", "fellow; dude"], "초급", "오늘은 날씨가 너무 좋아서 친구랑 한강에 갔어요."),
            ("편의점", "편의점에서", ["convenience store"], "초급", "우리는 편의점에서 라면을 사 먹었는데 정말 맛있었어요."),
            ("맛있다", "맛있었어요", ["tasty; delicious"], "초급", "우리는 편의점에서 라면을 사 먹었는데 정말 맛있었어요."),
            ("쐬다", "쐬니까", ["expose oneself; air oneself", "be stung"], "중급", "그래서 이렇게 밖에 나와서 바람을 쐬니까 기분이 훨씬 나아졌어요."),
            ("나아지다", "나아졌어요", ["improve; enhance"], "중급", "그래서 이렇게 밖에 나와서 바람을 쐬니까 기분이 훨씬 나아졌어요."),
            ("그리움", "그리움이", ["longing; yearning for someone far away or gone"], "고급", "너를 처음 만났던 그 날의 그리움이 아직도 아련해요."),
            ("아련하다", "아련해요", ["(of a memory or sound) faint; dim; vague and far away"], "고급", "너를 처음 만났던 그 날의 그리움이 아직도 아련해요."),
        ]
        for (index, sample) in samples.enumerated() {
            let word = Word(korean: sample.0)
            word.form = sample.1
            word.translation = sample.2.joined(separator: "\n")
            word.shortTranslation = ShortTranslation.make(from: sample.2)
            word.wordLevel = WordLevel(dictionaryLevel: sample.3, frequencyRank: nil)
            word.sentence = sample.4
            word.partOfSpeech = sample.0.hasSuffix("다") ? "동사" : "명사"
            word.order = index
            word.isTicked = index != 5
            if index != 2, let base = ProcessInfo.processInfo.environment["APP_PIXABAY_URL"], let url = URL(string: base) {
                word.pictureURL = url.deletingLastPathComponent().appending(path: "img/\(word.shortTranslation).png").absoluteString
            }
            word.japanese = ["てんき【天気】", "ともだち【友達】", "コンビニ", "おいしい【美味しい】", "あびる【浴びる】", "よくなる【良くなる】", "なつかしさ【懐かしさ】", "かすか【微か】"][index]
            word.session = session
            context.insert(word)
        }
        for (index, korean) in ["오늘", "가다"].enumerated() {
            let known = Word(korean: korean)
            known.wordStatus = .alreadyInAnki
            known.order = samples.count + index
            known.session = session
            context.insert(known)
        }
        let older = MiningSession(text: "[Verse 1]\n별빛이 내린 밤 너와 걷던 길\n아직도 그 노래가 들려")
        older.createdAt = Date.now.addingTimeInterval(-86_400 * 2)
        context.insert(older)
        for (index, korean) in ["별빛", "내리다", "걷다", "노래"].enumerated() {
            let word = Word(korean: korean)
            word.order = index
            word.wordStatus = index < 3 ? .added : .new
            word.session = older
            context.insert(word)
        }
        seedStatuses(session, context)
        seedHistory(context)
        try? context.save()
        model.words.load()
        model.currentSessionID = session.uid
        model.selection = nil
    }

    /// The text as Find Words reads it, and a status for every stage (S-039): words met before
    /// (Seen), in the deck (Learning), marked Known, one unticked (Ignored), the rest New.
    private static func seedStatuses(_ session: MiningSession, _ context: ModelContext) {
        let lines = session.text.split(separator: "\n").map { String($0).trimmingCharacters(in: .whitespaces) }
        let chunks: [(String, String)] = [
            ("오늘은", "오늘"), ("날씨가", "날씨"), ("너무", "너무"), ("좋아서", "좋다"), ("친구랑", "친구"), ("한강에", "한강"), ("갔어요", "가다"),
            ("우리는", "우리"), ("편의점에서", "편의점"), ("라면을", "라면"), ("먹었는데", "먹다"), ("정말", "정말"), ("맛있었어요", "맛있다"),
            ("그래서", "그래서"), ("이렇게", "이렇게"), ("밖에", "밖"), ("나와서", "나오다"), ("바람을", "바람"), ("쐬니까", "쐬다"),
            ("기분이", "기분"), ("훨씬", "훨씬"), ("나아졌어요", "나아지다"),
            ("너를", "너"), ("처음", "처음"), ("만났던", "만나다"), ("날의", "날"), ("그리움이", "그리움"), ("아직도", "아직도"), ("아련해요", "아련하다"),
        ]
        var occurrences: [TextReading.Occurrence] = []
        for (index, line) in lines.enumerated() {
            let ns = line as NSString
            for (chunk, lemma) in chunks {
                let range = ns.range(of: chunk)
                if range.location != NSNotFound {
                    occurrences.append(.init(sentence: index, start: range.location, end: range.location + range.length, lemmas: [lemma]))
                }
            }
        }
        session.reading = TextReading(sentences: lines, lineEnds: lines.map { _ in true }, occurrences: occurrences)
        let before = session.createdAt.addingTimeInterval(-86_400 * 3)
        let known = ["너무", "좋다", "우리", "먹다", "정말", "그래서", "이렇게", "너", "처음", "만나다", "날", "아직도", "기분", "밖", "나오다"]
        for lemma in known {
            let mark = WordMark(lemma: lemma)
            mark.markKind = .known
            mark.seenAt = before
            context.insert(mark)
        }
        for lemma in ["오늘", "가다", "바람", "친구"] {
            let mark = WordMark(lemma: lemma)
            mark.addedAt = before
            mark.seenAt = before
            context.insert(mark)
        }
        for lemma in ["라면", "한강", "훨씬", "날씨"] {
            let mark = WordMark(lemma: lemma)
            mark.seenAt = before
            context.insert(mark)
        }
        let ignored = WordMark(lemma: "나아지다")
        ignored.markKind = .ignored
        context.insert(ignored)
    }

    /// A year of study for the Stats page: busier lately, weekends busiest, a two-week
    /// break in summer, and a 12-day streak up to yesterday (S-033). The same every run.
    private static func seedHistory(_ context: ModelContext) {
        var seed: UInt64 = 19
        func random() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 11) / Double(1 << 53)
        }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let words: [(String, Int, WordLevel)] = [
            ("사람", 40, .beginner), ("시간", 70, .beginner), ("친구", 310, .beginner), ("날씨", 900, .beginner),
            ("학교", 306, .beginner), ("마음", 150, .beginner), ("편의점", 4_200, .intermediate), ("바람", 1_800, .beginner),
            ("나아지다", 6_500, .intermediate), ("쐬다", 9_100, .intermediate), ("그리움", 12_400, .advanced),
            ("아련하다", 28_000, .advanced), ("별빛", 15_000, .advanced), ("노래", 600, .beginner),
        ]
        let points = GrammarCatalog.of(.nikl).lessons.flatMap(\.points).map(\.markID)
        var wordIndex = 0, pointIndex = 0
        var marked = Set(((try? context.fetch(FetchDescriptor<GrammarMark>())) ?? []).map(\.pointID))
        for back in stride(from: 364, through: 1, by: -1) {
            guard let day = calendar.date(byAdding: .day, value: -back, to: today) else { continue }
            let weekend = calendar.isDateInWeekend(day)
            var chance = 0.16 + 0.58 * Double(364 - back) / 364 + (weekend ? 0.12 : 0)
            if (138...151).contains(back) { chance = 0 }
            let streak = back <= 12
            let at = day.addingTimeInterval(3_600 * (9 + 10 * random()))
            if random() < chance * 0.6 {
                for text in 0..<(1 + (random() < 0.3 ? 1 : 0)) {
                    let event = StudyEvent(kind: .mined, date: at.addingTimeInterval(Double(text) * 600), ref: UUID().uuidString)
                    event.amount = 200 + Int(random() * 900)
                    context.insert(event)
                }
            }
            var added = random() < chance * 0.85 ? Int(2 + random() * random() * 44) : 0
            if streak && added == 0 { added = 4 + Int(random() * 10) }
            if back == 13 { added = 0 }
            for index in 0..<added {
                let word = words[wordIndex % words.count]
                wordIndex += 1
                let event = StudyEvent(kind: .added, date: at.addingTimeInterval(Double(index) * 20), ref: UUID().uuidString,
                                       subject: wordIndex <= words.count ? word.0 : "\(word.0)\(wordIndex)")
                event.level = word.2.rawValue
                event.frequencyRank = wordIndex <= words.count ? word.1 : Int(pow(random(), 2.4) * 30_000) + 1
                context.insert(event)
            }
            if back != 13, random() < chance * 0.26 {
                for _ in 0..<(1 + (random() < 0.35 ? 1 : 0)) where pointIndex < points.count {
                    let id = points[pointIndex]
                    pointIndex += 1
                    context.insert(StudyEvent(kind: .grammar, date: at, ref: id, subject: id))
                    guard !marked.contains(id) else { continue }
                    marked.insert(id)
                    let mark = GrammarMark(pointID: id)
                    mark.grammarStatus = back > 30 ? .known : .learning
                    mark.updatedAt = at
                    context.insert(mark)
                }
            }
        }
    }

    /// Dictionaries like the user's own (KRDICT, CC100, 발음), with KRDICT JP turned off.
    private static func seedDictionaries(_ library: DictionaryLibrary) {
        guard let store = library.mainStore, library.dictionaries.isEmpty else { return }
        _ = try? store.addDictionary(title: "KRDICT", revision: "krdict_4_9_2023", kind: .translations, terms: [
            ("먹다", "동사", "초급", ["eat; have"]), ("학교", "명사", "초급", ["school"]),
            ("가꾸다", "동사", "중급", ["cultivate; grow"]), ("그리움", "명사", "고급", ["longing; yearning"]),
        ], entryCount: 142_789)
        _ = try? store.addDictionary(title: "KRDICT JP", revision: "krdictjp_290123", kind: .translations, entryCount: 51_336)
        _ = try? store.addDictionary(title: "CC100-Korean", revision: "CC100-ko-1223", kind: .frequency,
                                     ranks: ["먹다": 285, "학교": 306], entryCount: 219_490)
        _ = try? store.addDictionary(title: "발음", revision: "ipa1", kind: .pronunciation, entryCount: 251_849)
        library.reload()
        if let japanese = library.dictionaries.first(where: { $0.title == "KRDICT JP" }) { library.setEnabled(false, japanese) }
    }
}
