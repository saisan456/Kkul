import AppKit
import CryptoKit
import SwiftData
import KkulKit

/// Self-test for agents: runs the app's real functions on a test store,
/// prints PASS or FAIL per check, and quits with exit code 0 or 1.
///   APP_STORE=/tmp/Kkul-self.store ~/Applications/Kkul.app/Contents/MacOS/Kkul --selftest
/// (tools/selftest.sh does this.) Add a check for every story with logic.
@MainActor
enum SelfTest {
    static var requested: Bool { CommandLine.arguments.contains("--selftest") }
    /// Read by AppDelegate.applicationWillTerminate.
    static var exitCode: Int32 = 0
    private static var failures = 0
    private static var count = 0

    static func runIfRequested(model: AppModel) {
        guard requested else { return }
        // Print each line at once, so a crash keeps the lines before it.
        setvbuf(stdout, nil, _IOLBF, 0)
        guard Store.isOverridden else {
            print("SELFTEST refused: set APP_STORE to a file in /tmp")
            finish(code: 1)
            return
        }
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            let context = model.container.mainContext
            func words() -> [Word] { (try? context.fetch(FetchDescriptor<Word>())) ?? [] }

            let before = words().count
            let word = Word(korean: " 먹다 ")
            context.insert(word)
            try? context.save()
            check("a word can be saved", words().count == before + 1)
            check("saved words are cleaned", word.korean == "먹다")
            check("new words start as New", word.status == "new")
            context.delete(word)
            try? context.save()
            check("deleting a word removes it", words().count == before)
            check("Korean text is normalized", KoreanText.clean("\u{1106}\u{1165}\u{11A8}") == "먹")

            // S-004: the fake AnkiConnect from tools/selftest.sh answers; a closed port doesn't.
            check("Kkul connects to AnkiConnect", await model.anki.check() == .connected(version: 6), "\(model.anki.state)")
            let realAddress = model.anki.address
            model.anki.address = "http://127.0.0.1:1"
            check("a closed port means Anki isn't open", await model.anki.check() == .ankiNotOpen)
            model.anki.address = realAddress
            await model.anki.check()
            check("level decks sit under the parent deck", model.anki.deck(for: .intermediate) == "Korean::Kkul::2 Intermediate")
            // Open Anki in the background: off by default, and never from a test run or when Anki runs.
            check("opening Anki at start is off by default", !model.anki.opensInBackgroundAtLaunch)
            check("with the setting on, Kkul opens a closed Anki at start",
                  AnkiLaunch.opensAtStart(enabled: true, isInstalled: true, isRunning: false, isTestRun: false))
            check("Kkul leaves a running Anki alone at start",
                  !AnkiLaunch.opensAtStart(enabled: true, isInstalled: true, isRunning: true, isTestRun: false))
            check("tests and snapshots never open Anki",
                  !AnkiLaunch.opensAtStart(enabled: true, isInstalled: true, isRunning: false, isTestRun: Store.isOverridden))
            check("Kkul doesn't open Anki at start on its own after this launch", await !model.anki.openAtLaunchIfWanted())
            check("Open Anki in Background just reports a reachable Anki", await model.anki.openAnkiInBackground())

            // S-001: import a small Yomichan zip through the Dictionaries page's code path.
            let library = model.library
            let before2 = library.dictionaries.count
            if let zip = makeSampleZip() {
                library.importFiles([zip])
                for _ in 0..<100 where !library.jobs.isEmpty { try? await Task.sleep(for: .seconds(0.1)) }
                check("importing a dictionary adds it to the list", library.dictionaries.count == before2 + 1,
                      library.jobs.first?.error ?? "")
                library.importFiles([zip])
                for _ in 0..<100 where library.jobs.first?.error == nil && !library.jobs.isEmpty { try? await Task.sleep(for: .seconds(0.1)) }
                check("importing it twice says it is already imported",
                      library.jobs.first?.error == "Sample is already imported.", library.jobs.first?.error ?? "no error")
                library.jobs.removeAll()

                // Two imports started together run one after the other instead of failing with "database is locked".
                let count = library.dictionaries.count
                if let other = makeSampleZip(name: "sample3", title: "Sample 3") {
                    library.importFiles([other, other.deletingLastPathComponent().appending(path: "Kkul-selftest-sample.zip")])
                    for _ in 0..<150 where library.jobs.contains(where: { $0.error == nil }) { try? await Task.sleep(for: .seconds(0.1)) }
                    check("imports started together don't lock each other out",
                          library.dictionaries.count == count + 1 && library.jobs.map(\.error) == ["Sample is already imported."],
                          "\(library.jobs.map { $0.error ?? "running" })")
                    library.jobs.removeAll()
                    if let third = library.dictionaries.first(where: { $0.title == "Sample 3" }) { library.remove(third) }
                }

                await downloadChecks(model)

                // S-003: Find Words reads the draft and saves a session grouped by level.
                model.draft = "학교에서 친구랑 밥을 먹었어요."
                model.findWords()
                for _ in 0..<100 where model.isFinding || model.currentSession == nil { try? await Task.sleep(for: .seconds(0.1)) }
                let found = model.currentSession?.sortedWords ?? []
                check("Find Words finds dictionary forms", found.map(\.korean) == ["학교", "먹다"], "\(found.map(\.korean))")
                check("found words get their level", found.allSatisfy { $0.wordLevel == .beginner })
                for _ in 0..<50 where found.contains(where: { $0.wordStatus == .notChecked }) || model.isCheckingAnki {
                    try? await Task.sleep(for: .seconds(0.1))
                }
                // The fake Anki has 먹다 (as <b>먹다</b>) in Korean::Vocab and 학교 in Korean.
                check("words already in the Korean deck are hidden", found.allSatisfy { $0.wordStatus == .alreadyInAnki },
                      "\(found.map { "\($0.korean) \($0.status)" })")
                let realAddress2 = model.anki.address
                model.anki.address = "http://127.0.0.1:1"
                await model.checkAnki()
                check("without Anki, words show Not checked and stay visible",
                      found.allSatisfy { $0.wordStatus == .notChecked || $0.wordStatus == .alreadyInAnki })
                model.anki.address = realAddress2
                await model.anki.check()
                await model.checkAnki()
                check("found words keep their sentence and form",
                      found.last?.form == "먹었어요" && found.last?.sentence == "학교에서 친구랑 밥을 먹었어요.")
                check("words no dictionary has are listed apart",
                      Set(model.currentSession?.notInDictionary ?? []) == ["친구랑", "밥을"], model.currentSession?.notInDictionaryText ?? "")
                check("new words start ticked", found.allSatisfy(\.isTicked))
                model.editText()
                check("Edit Text brings the text back", model.draft == "학교에서 친구랑 밥을 먹었어요." && model.currentSessionID == nil)
                await addToAnkiChecks(model)
                if let sample = library.dictionaries.first(where: { $0.title == "Sample" }) {
                    library.setEnabled(false, sample)
                    check("turning a dictionary off keeps it in the list, off",
                          library.dictionaries.first { $0.id == sample.id }?.isEnabled == false)
                    library.remove(sample)
                    check("removing a dictionary takes it out of the list", library.dictionaries.count == before2)
                }
            } else {
                check("sample zip could be made", false)
            }

            await grammarChecks(model)
            tourChecks(model)
            await readerChecks(model)
            await reviewChecks(model)

            print(failures == 0 ? "SELFTEST PASS \(count) checks" : "SELFTEST FAIL \(failures) of \(count) checks")
            finish(code: failures == 0 ? 0 : 1)
        }
    }

    /// S-034: the welcome tour and the settings it sets.
    private static func tourChecks(_ model: AppModel) {
        check("the tour doesn't open by itself on a test store", !model.shouldStartTour)
        let anki = model.anki
        check("word cards go into level decks by default", anki.deck(for: .beginner) == "Korean::Kkul::1 Beginner")
        anki.splitsByLevel = false
        check("without level decks, word cards share Kkul's folder", anki.deck(for: .advanced) == "Korean::Kkul")
        anki.folderDeck = ""
        check("an empty folder puts cards straight into the chosen deck",
              anki.deck(for: .advanced) == "Korean" && anki.grammarDeck == "Korean::Grammar")
        anki.folderDeck = "Kkul"
        anki.splitsByLevel = true

        model.startTour()
        check("Help > Kkul Tour opens the tour at the welcome", model.showsTour && model.tour.step == .welcome)
        model.tourNext()
        check("Continue goes to the next step", model.tour.step == .demo)
        model.tourBack()
        model.tourSecondary()
        check("I've used Kkul before jumps to setup, Japanese first", model.tour.step == .japanese)
        model.tourNext()
        check("the Japanese question comes before the dictionaries", model.tour.step == .dictionaries)
        model.tourNext()
        check("the word reader step follows the dictionaries", model.tour.step == .reader)
        model.tourSecondary()
        #if PRIVATE_COURSE
        check("skipping the reader keeps Standard", model.tour.step == .grammar && !model.reader.usesKiwi)
        model.tourNext()
        check("Continue on grammar waits for an answer", model.tour.step == .grammar && model.tour.nudge == 1)
        model.tour.grammarChoice = .official
        model.tourNext()
        check("Official list only hides the private course", !model.showsCourse && model.tour.step == .media)
        model.page = .grammar
        check("without the private course, Grammar opens the official list", model.page == .grammarOfficial)
        model.tab = .grammar
        check("the Grammar tab opens the official list too", model.page == .grammarOfficial)
        model.tour.grammarChoice = .both
        model.tour.courseLesson = 12
        model.applyGrammarChoice()
        let watched = GrammarCatalog.beginner.points.filter { $0.lesson <= 12 }
        check("both courses bring the private course back and mark the videos watched as Known",
              model.showsCourse && watched.allSatisfy { model.grammarMark(for: $0)?.grammarStatus == .known })
        model.setGrammarStatus(.new, for: watched)
        #else
        check("skipping the reader keeps Standard and goes on to pictures and audio",
              model.tour.step == .media && !model.reader.usesKiwi)
        #endif
        model.go(to: .anki, direction: 1)
        model.tourNext()
        check("the look-up-anywhere step follows Anki", model.tour.step == .lookup)
        model.tourNext()
        check("then where cards go", model.tour.step == .decks)
        // S-038: the menu bar and the background.
        check("Kkul offers to stay in the menu bar, and doesn't open at login by default", model.keepsInMenuBar && !Background.opensAtLogin)
        model.lookup.isEnabled = false
        check("without Hover Lookup, closing the window quits", !model.staysInMenuBar)
        model.lookup.isEnabled = true
        check("with Hover Lookup, closing the window keeps Kkul in the menu bar", model.staysInMenuBar)
        model.keepsInMenuBar = false
        check("unless keeping Kkul in the menu bar is off", !model.staysInMenuBar)
        model.keepsInMenuBar = true
        model.lookup.isEnabled = false
        check("the menu bar drop is drawn for on and off", MenuBarIcon.image(on: true).isTemplate && MenuBarIcon.image(on: false).size.width == 18)
        model.addsJapanese = false
        check("answering No to Japanese turns the Japanese line off", !model.addsJapanese)
        model.addsJapanese = true
        model.skipTour()
        check("Skip tour goes to the last screen", model.tour.step == .done)
        model.finishTour(then: .newText)
        check("finishing the tour returns to Mine and remembers it", !model.showsTour && model.page == .mine && model.hasSeenTour)
    }

    /// S-037: picking Kiwi loads its model (APP_KIWI_MODEL points at Vendor/kiwi-model), Kkul
    /// reads with it, and Standard comes back when it's turned off. APP_TEST_KIWI_DOWNLOAD=1
    /// also downloads the real model once (about 90 MB) to check the download.
    private static func readerChecks(_ model: AppModel) async {
        let reader = model.reader
        guard reader.isDownloaded || ProcessInfo.processInfo.environment["APP_TEST_KIWI_DOWNLOAD"] == "1" else {
            print("SKIP Kiwi checks: no model (tools/fetch-kiwi.sh --model)")
            return
        }
        reader.usesKiwi = true
        for _ in 0..<1800 where reader.analyzer == nil {
            if case .failed = reader.state { break }
            try? await Task.sleep(for: .seconds(0.1))
        }
        check("picking Kiwi gets its model ready", reader.state == .ready && reader.analyzer != nil, "\(reader.state)")
        // Its own little dictionary: earlier checks remove the test dictionaries.
        let url = URL(fileURLWithPath: Store.url.path + "-kiwi-check.sqlite")
        try? FileManager.default.removeItem(at: url)
        if let analyzer = reader.analyzer, let store = try? DictionaryStore(url: url) {
            _ = try? store.addDictionary(title: "KRDICT", revision: "test", kind: .translations, terms: [
                ("친구", "명사", "초급", ["friend"]), ("꽃", "명사", "초급", ["flower"]),
                ("가꾸다", "동사", "중급", ["grow; cultivate"]), ("듣다", "동사", "초급", ["listen"]), ("들다", "동사", "초급", ["lift"]),
            ], entryCount: 5)
            let finder = WordFinder(store: store, kiwi: analyzer)
            let words = (try? finder.find(in: "친구랑 꽃을 가꿔요.").words.map(\.korean)) ?? []
            check("with Kiwi, Find Words reads words in context and checks them in the dictionaries",
                  words == ["친구", "꽃", "가꾸다"], "\(words)")
            let listen = (try? finder.lookup("들으면", sentence: "그 노래 들으면 눈물이 나").first?.korean) ?? nil
            check("with Kiwi, hover lookup reads 들으면 as 듣다", listen == "듣다", "\(listen ?? "nil")")
        }
        try? FileManager.default.removeItem(at: url)
        // S-038: let go when idle, back on the next use.
        reader.sleep()
        let during = reader.analyzerForUse()
        for _ in 0..<600 where reader.analyzer == nil { try? await Task.sleep(for: .seconds(0.1)) }
        check("Kiwi idles out of memory and loads again on the next lookup", during == nil && reader.analyzer != nil)
        reader.usesKiwi = false
        check("turning Kiwi off goes back to Standard", reader.analyzer == nil && !reader.usesKiwi)
    }

    /// S-039: what you've met, added, marked and unticked, and the score.
    private static func wordStateChecks(_ model: AppModel) async {
        let states = model.words
        guard let session = model.currentSession, let reading = session.reading else {
            check("a mined text keeps its reading", false, "no reading")
            return
        }
        check("a mined text keeps its reading", !reading.occurrences.isEmpty && reading.sentences.count >= 1)
        let lemmas = Set(reading.occurrences.flatMap(\.lemmas))
        check("Find Words marks the words it found as Seen or better",
              lemmas.allSatisfy { states.state($0) != .new }, "\(lemmas.map { "\($0) \(states.state($0))" })")
        check("an unticked word is Ignored", states.state("그리움") == .ignored)
        if let added = session.words.first(where: { $0.wordStatus == .added || $0.wordStatus == .alreadyInAnki }) {
            check("a word in the Anki deck is Learning", states.state(added.korean) == .learning, "\(added.korean) \(states.state(added.korean))")
            states.setMark(.known, for: [added.korean])
            check("marking a word Known beats the deck", states.state(added.korean) == .known)
            states.setMark(.none, for: [added.korean])
        }
        if let target = lemmas.first(where: { states.state($0) == .seen }) {
            let before = reading.comprehension(state: { states.state($0) }).knownTokens
            states.setMark(.known, for: [target])
            let after = reading.comprehension(state: { states.state($0) }).knownTokens
            check("marking a word Known raises the comprehension score", after > before, "\(before) → \(after)")
            states.setMark(.none, for: [target])
        }
        if let fresh = session.words.first(where: { $0.wordStatus != .added && $0.wordStatus != .alreadyInAnki && !states.isInDeck($0.korean) }) {
            states.setMark(.none, for: [fresh.korean])
            if !fresh.isTicked { model.setTicked(true, fresh) }
            // 그리움 was met in an earlier text here, so it's Seen; before that text it was New.
            check("a word met in an earlier text is Seen, and New in texts before it",
                  [.new, .seen].contains(model.state(of: fresh)) && states.state(fresh.korean, before: .distantPast) == .new,
                  "\(fresh.korean) \(model.state(of: fresh))")
            model.toggleKnown(fresh)
            check("Mark as Known unticks the word without ignoring it",
                  !fresh.isTicked && states.mark(of: fresh.korean) == .known && model.state(of: fresh) == .known)
            check("a Known word starts unticked in later texts", states.startsUnticked.contains(fresh.korean))
            model.toggleKnown(fresh)
            check("Mark as Known again takes it back", states.mark(of: fresh.korean) == .none)
            model.toggleIgnored(fresh)
            check("Ignore unticks the word and marks it Ignored", !fresh.isTicked && model.state(of: fresh) == .ignored)
            model.toggleIgnored(fresh)
            check("Ignore again ticks it back", fresh.isTicked && states.mark(of: fresh.korean) == .none)
        }
        let score = reading.comprehension { states.state($0, before: session.createdAt) }
        check("the stage bar adds up to 100%", score.shares.isEmpty || score.shares.map(\.percent).reduce(0, +) == 100)
        // S-040: the text, the rows and the Sentence box are linked.
        if let word = session.words.first(where: { $0.wordStatus != .alreadyInAnki && !$0.form.isEmpty }),
           let index = model.sentenceIndex(of: word) {
            check("a word's Sentence box finds its sentence in the text", reading.sentences[index].contains(word.form),
                  "\(word.form) in \(reading.sentences[index])")
            model.selection = nil
            model.selectWord(lemma: word.korean)
            check("clicking a word in the text selects its row", model.selection == word.uid)
            model.showsTextColumn = false
            model.showSentence(of: word)
            check("Show in Text opens the full text on a narrow page and jumps to the sentence",
                  model.showsWholeText && model.textJump?.sentence == index)
            model.showsWholeText = false
            model.textJump = nil
            model.selection = nil
            let lines = ReadingTextView.paragraphs(reading)
            check("the text keeps its lines", lines.flatMap { $0 } == Array(reading.sentences.indices))
        }
        let rows = (try? model.container.mainContext.fetchCount(FetchDescriptor<WordMark>())) ?? 0
        model.backfillWordMarksIfNeeded()
        model.backfillWordMarksIfNeeded()
        check("the one-time status backfill doesn't run again over existing statuses",
              ((try? model.container.mainContext.fetchCount(FetchDescriptor<WordMark>())) ?? 0) == rows)
        // A text mined before statuses: its reading comes back when it opens.
        session.reading = nil
        await model.ensureReading(session)
        check("an old text gets its reading when it opens", session.reading?.occurrences.isEmpty == false)
    }

    /// The study log's entries, of one kind or all.
    private static func studyEvents(_ model: AppModel, _ kind: StudyKind? = nil) -> [StudyEvent] {
        let all = (try? model.container.mainContext.fetch(FetchDescriptor<StudyEvent>())) ?? []
        return kind.map { kind in all.filter { $0.kind == kind.rawValue } } ?? all
    }

    /// The grammar trail: checkpoints open in order as every point in them becomes Known.
    private static func trailChecks(_ model: AppModel) async {
        let trail = AppModel.trail(course)
        #if PRIVATE_COURSE
        check("the private course's trail has a checkpoint for every video, in six regions",
              trail.checkpoints.count == 91 && trail.sections.count == 6 && trail.sections.allSatisfy { !$0.checkpoints.isEmpty })
        #endif
        check("the Official trail puts level 1 in Seoul and level 6 in Jeju",
              AppModel.trail(.nikl).sections.first?.checkpoints.first?.subtitle.hasPrefix("Level 1") == true
              && AppModel.trail(.nikl).sections.last?.checkpoints.last?.subtitle.hasPrefix("Level 6") == true)
        let first = trail.checkpoints[0], second = trail.checkpoints[1]
        let before = model.knownGrammar()
        model.setGrammarStatus(.new, for: first.pointIDs)
        check("Kkul starts on the first checkpoint", trail.current(known: model.knownGrammar())?.id == first.id)
        model.setGrammarStatus(.known, for: second.pointIDs)
        check("knowing a later lesson doesn't open it early", trail.states(known: model.knownGrammar())[second.id] == .locked)
        model.setGrammarStatus(.known, for: first.pointIDs)
        check("knowing every point of a checkpoint moves Kkul on",
              trail.states(known: model.knownGrammar())[first.id] == .done && trail.current(known: model.knownGrammar())?.id != first.id)
        model.page = coursePage
        model.openCheckpoint(first.id, source: course)
        check("opening a checkpoint shows its lesson on its first point",
              model.openCheckpoints[course] == first.id && first.pointIDs.contains(model.grammarSelections[course] ?? ""))
        model.revealCheckpoint(second.id, source: course)
        check("search results walk to the checkpoint and open its card",
              model.openCheckpoints[course] == nil && model.trailPopovers[course] == second.id)
        model.trailPopovers[course] = nil
        // Leave the marks as they were.
        model.setGrammarStatus(.new, for: (first.pointIDs + second.pointIDs).filter { !before.contains($0) })
        // Kkul walks on when his checkpoint is done (Reduce Motion just puts him there).
        model.trailKkulAt[course] = nil
        model.trailWalks[course] = nil
        model.noteKkul(at: first.id, source: course)
        check("Kkul's first look puts him on his checkpoint without a walk", model.trailKkulAt[course] == first.id && model.trailWalks[course] == nil)
        model.noteKkul(at: second.id, source: course)
        let walks = model.trailWalks[course] ?? []
        check("a done lesson walks Kkul on to the next checkpoint", Motion.reduceMotion
              ? walks.isEmpty && model.trailKkulAt[course] == second.id
              : walks.count == 1 && walks[0].kind == .along && walks[0].first == 0 && walks[0].to == 1 && walks[0].steps == 1)
        if let walk = walks.first {
            let a = CGPoint(x: 340, y: 743), b = CGPoint(x: 290, y: 895)
            check("the walk starts on the old checkpoint and lands on the new one",
                  walk.pose(at: 0, along: [a, b]).point == a && walk.pose(at: walk.duration, along: [a, b]).point == b)
        }
        // Finishing a region: he presses its stamp, then walks into the next region.
        model.trailWalks[course] = nil
        let seoul = trail.sections[0].checkpoints, bukhansan = trail.sections[1].checkpoints
        model.trailKkulAt[course] = seoul[seoul.count - 1].id
        model.noteKkul(at: bukhansan[0].id, source: course)
        let journey = model.trailWalks[course] ?? []
        check("finishing a region presses its stamp and walks into the next one", Motion.reduceMotion
              ? journey.isEmpty && model.trailKkulAt[course] == bukhansan[0].id
              : journey.map(\.kind) == [.toStamp, .enter] && journey[0].region == .seoul && journey[0].steps == 1
                && journey[1].region == .bukhansan && journey[1].to == 0 && journey[1].delay > journey[0].duration)
        model.trailWalks[course] = nil
        model.trailKkulAt[course] = bukhansan[0].id
        model.noteKkul(at: trail.sections[3].checkpoints[0].id, source: course)
        check("jumping several regions places Kkul without a walk", model.trailWalks[course] == nil)
        model.trailKkulAt[course] = nil
        check("every region has its scene and ground art", TrailRegion.allCases.allSatisfy { region in
            [false, true].allSatisfy { TrailImages.image(region, .scene, dark: $0) != nil && TrailImages.image(region, .ground, dark: $0) != nil }
        })
    }

    /// The trail the grammar checks walk: the private course's when the build has it, else the official one,
    /// and two of its points ("can, can't" and the past tense).
    #if PRIVATE_COURSE
    private static let course = GrammarSource.course, coursePage = Page.grammar
    private static let canCantID = "can-cant", pastTenseID = "past-tense"
    #else
    private static let course = GrammarSource.nikl, coursePage = Page.grammarOfficial
    private static let canCantID = "nikl-42", pastTenseID = "nikl-21"
    #endif

    /// S-023 to S-026: the catalog, marks, grammar cards, and grammar in mined text.
    private static func grammarChecks(_ model: AppModel) async {
        let catalog = GrammarCatalog.of(course)
        #if PRIVATE_COURSE
        check("the grammar catalog has every video from 10 to 100", Set(catalog.points.map(\.lesson)) == Set(10...100))
        #endif
        check("searching grammar finds 수 있다", catalog.search("수 있").contains { $0.id == canCantID })
        model.setGrammarStatus(.known, for: [canCantID])
        model.setGrammarStatus(.learning, for: [pastTenseID])
        let marks = (try? model.container.mainContext.fetch(FetchDescriptor<GrammarMark>())) ?? []
        check("grammar marks are saved", marks.first { $0.pointID == canCantID }?.grammarStatus == .known
              && marks.first { $0.pointID == pastTenseID }?.grammarStatus == .learning)
        check("marking grammar logs it for Stats", Set(studyEvents(model, .grammar).map(\.ref)).isSuperset(of: [canCantID, pastTenseID]))
        model.setGrammarStatus(.new, for: [canCantID])
        check("a mark can go back to New", model.grammarMark(canCantID)?.grammarStatus == .new)
        check("going back to New takes back today's mark in Stats", !studyEvents(model, .grammar).contains { $0.ref == canCantID })
        model.showGrammar(pastTenseID)
        check("opening a grammar point shows the Grammar page", model.page == coursePage && model.grammarSelections[course] == pastTenseID)
        check("opening a grammar point opens its checkpoint's lesson",
              model.openCheckpoints[course] == AppModel.trail(course).checkpoint(containing: pastTenseID)?.id)
        model.closeCheckpoint()
        check("Back to Trail leaves the lesson page", model.openCheckpoints[course] == nil)
        await trailChecks(model)

        // S-027: NIKL's official list (with a private course, sharing marks with the points it matches).
        let official = GrammarCatalog.official
        check("the official list has NIKL's 336 items in six levels", official.points.count == 336
              && Set(official.points.compactMap { $0.official?.level }) == Set(1...6))
        check("every official item has its own meaning, forms and examples",
              official.points.allSatisfy { !$0.meaning.isEmpty && !$0.forms.isEmpty && !$0.examples.isEmpty },
              official.points.filter { $0.meaning.isEmpty || $0.forms.isEmpty || $0.examples.isEmpty }.map(\.id).joined(separator: " "))
        #if PRIVATE_COURSE
        model.setGrammarStatus(.known, for: ["nikl-42"])
        check("marking an official item marks its twin in the private course", model.grammarMark("can-cant")?.grammarStatus == .known)
        model.setGrammarStatus(.new, for: ["can-cant"])
        #else
        // A store from a build with a course: its marks, log and pages mean nothing here, and break nothing.
        let foreign = GrammarMark(pointID: "can-cant")
        foreign.grammarStatus = .known
        model.container.mainContext.insert(foreign)
        model.container.mainContext.insert(StudyEvent(kind: .grammar, ref: "can-cant", subject: "can-cant"))
        try? model.container.mainContext.save()
        check("marks from a course this build doesn't have are left alone",
              AppModel.grammarPoint("can-cant") == nil && model.grammarMark("nikl-42")?.grammarStatus != .known
              && !AppModel.trail(.nikl).checkpoints.isEmpty)
        check("a page or Settings tab this build doesn't have opens the defaults",
              Page(rawValue: "grammar") == nil && SettingsTab(rawValue: "grammar") == nil)
        model.container.mainContext.delete(foreign)
        #endif
        model.setGrammarStatus(.learning, for: ["nikl-113"])
        check("an official-only item keeps its own mark", model.grammarMark("nikl-113")?.grammarStatus == .learning)
        model.showGrammar("nikl-113")
        check("opening an official item shows the official page", model.page == .grammarOfficial && model.grammarSelections[.nikl] == "nikl-113")

        // S-025: a grammar card in the Grammar deck, once.
        await model.anki.check()
        // An Anki that already has the grammar note type from an older Kkul, with its "Video" field.
        let client = model.anki.client
        let oldFields = GrammarNoteType.fields.map { $0 == "Source" ? "Video" : $0 }
        try? await client.createModel(name: GrammarNoteType.name, fields: oldFields, css: "",
                                      templates: [.init(name: "Card 1", front: "{{Pattern}}", back: "{{Video}}")])
        try? await client.createDeck("Korean::Old")
        _ = try? await client.addNotes([.init(deck: "Korean::Old", model: GrammarNoteType.name,
                                              fields: ["Pattern": "old", "Video": "Video 1", "GrammarID": "old"], tags: [])])
        model.addGrammarToAnki([canCantID])
        for _ in 0..<100 where model.isAddingGrammar { try? await Task.sleep(for: .seconds(0.1)) }
        let state = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "/tmp/Kkul-fake-anki.json")))) as? [String: Any] ?? [:]
        let allGrammar = (state["notes"] as? [[String: Any]] ?? []).filter { $0["model"] as? String == GrammarNoteType.name }
        let oldNote = allGrammar.first { $0["deck"] as? String == "Korean::Old" }
        let notes = allGrammar.filter { $0["deck"] as? String != "Korean::Old" }
        let grammarFields = (state["models"] as? [String: [String]])?[GrammarNoteType.name] ?? []
        check("an older grammar note type's Video field becomes Source, keeping what it held",
              grammarFields.contains("Source") && !grammarFields.contains("Video")
              && (oldNote?["fields"] as? [String: String])?["Source"] == "Video 1", "\(grammarFields)")
        if let id = oldNote?["id"] as? Int { try? await client.deleteNotes([id]) }
        check("a grammar card goes into the Grammar deck", notes.count == 1 && notes.first?["deck"] as? String == "Korean::Kkul::Grammar",
              "\(notes.map { $0["deck"] ?? "" }) \(model.grammarSummary ?? "")")
        check("a grammar card fills its Source field",
              ((notes.first?["fields"] as? [String: String])?["Source"] ?? "").isEmpty == false)
        #if PRIVATE_COURSE
        check("grammar cards are tagged with their video", (notes.first?["tags"] as? [String]) == ["kkul", "kkul::grammar", "kkul::video-29"])
        #else
        check("grammar cards are tagged with their level", (notes.first?["tags"] as? [String]) == ["kkul", "kkul::grammar", "kkul::nikl-level-1"])
        #endif
        check("a grammar point in Anki can't be added again", model.grammarAddBlocker([canCantID]) == "Already in Anki.")
        // Remove from Anki: undo a grammar card Kkul added.
        if let canCant = AppModel.grammarPoint(canCantID) {
            check("a grammar card Kkul added can be removed", model.canRemoveFromAnki(canCant))
            model.removeGrammarFromAnki(canCant)
            for _ in 0..<100 where model.isAddingGrammar { try? await Task.sleep(for: .seconds(0.1)) }
            let removed = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "/tmp/Kkul-fake-anki.json")))) as? [String: Any] ?? [:]
            let left = (removed["notes"] as? [[String: Any]] ?? []).filter { $0["model"] as? String == GrammarNoteType.name }
            check("removing a grammar card deletes it from Anki and allows adding it again",
                  left.isEmpty && !model.isInAnki(canCant) && model.grammarAddBlocker([canCantID]) == nil, model.grammarSummary ?? "")
            model.addGrammarToAnki([canCantID])
            for _ in 0..<100 where model.isAddingGrammar { try? await Task.sleep(for: .seconds(0.1)) }
            check("a removed grammar card can be added again", model.canRemoveFromAnki(canCant), model.grammarSummary ?? "")
            // A card that was in Anki before Kkul added it (note id unknown) is found by its GrammarID.
            model.mark(for: canCant).ankiNoteID = -1
            check("a grammar card with an unknown note id can still be removed", model.canRemoveFromAnki(canCant))
            model.removeGrammarFromAnki(canCant)
            for _ in 0..<100 where model.isAddingGrammar { try? await Task.sleep(for: .seconds(0.1)) }
            let found = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "/tmp/Kkul-fake-anki.json")))) as? [String: Any] ?? [:]
            let rest = (found["notes"] as? [[String: Any]] ?? []).filter { $0["model"] as? String == GrammarNoteType.name }
            check("removing it finds the card by its GrammarID and deletes it", rest.isEmpty && !model.isInAnki(canCant),
                  "\(rest.count) left; \(model.grammarSummary ?? "")")
            model.addGrammarToAnki([canCantID])
            for _ in 0..<100 where model.isAddingGrammar { try? await Task.sleep(for: .seconds(0.1)) }
        }

        // S-026: grammar in a mined text.
        let session = MiningSession(text: "한국에 갈 수 있어요. 어제 친구를 만났어요.")
        model.container.mainContext.insert(session)
        let found = model.grammarMatches(for: session).map(\.pointID)
        check("Find Words also finds the grammar in the text", found.contains(canCantID) && found.contains(pastTenseID), "\(found)")
        let session2 = MiningSession(text: "집에 도착하자마자 잤어요.")
        model.container.mainContext.insert(session2)
        check("official grammar only the official list has is found too", model.grammarMatches(for: session2).contains { $0.pointID == "nikl-113" })
        model.container.mainContext.delete(session2)
        model.container.mainContext.delete(session)
        model.page = .mine
    }

    /// S-041, S-042: studying a deck with Anki's scheduler, through the fake's review API.
    private static func reviewChecks(_ model: AppModel) async {
        let review = model.review
        func fakeReviews() -> [[String: Any]] {
            let state = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "/tmp/Kkul-fake-anki.json")))) as? [String: Any]
            return state?["reviews"] as? [[String: Any]] ?? []
        }
        func reviewedEvents() -> Int { studyEvents(model, .reviewed).count }

        model.page = .review
        await review.refresh()
        check("Review lists Anki's decks", review.availability == .ready && review.decks.contains { $0.name == "Korean" },
              "\(review.availability) \(review.decks.map(\.name))")
        check("decks come in Anki's tree order", review.decks.map(\.name) == review.decks.map(\.name).sorted(by: ReviewModel.treeOrder)
              && ReviewModel.treeOrder("Korean", "Korean::Kkul") && ReviewModel.treeOrder("Korean::Vocab", "Korean2"))
        let due = review.decks.first { $0.name == "Korean" }?.counts.due ?? 0
        check("Korean has cards due", due >= 2, "\(due)")
        check("Kkul words studies Kkul's folder", review.kkulDeck == "Korean::Kkul" && !review.kkulSharesParent)
        model.anki.folderDeck = ""
        check("an empty folder studies the parent deck and says so", review.kkulDeck == "Korean" && review.kkulSharesParent)
        model.anki.folderDeck = "Kkul"

        await review.start(deck: "Korean")
        check("studying shows the first card's question", review.study?.card?.rendered.questionHtml.isEmpty == false && review.study?.showsAnswer == false,
              review.problem ?? "")
        check("the counts are Anki's", review.study?.counts.due == due, "\(String(describing: review.study?.counts))")
        await review.answer(.good)
        check("a card can't be answered before its answer shows", fakeReviews().isEmpty)
        review.reveal()
        let answers = review.study?.card?.prediction.answers ?? []
        check("four answers, each with Anki's interval", answers.map(\.rating) == [.again, .hard, .good, .easy]
              && answers.allSatisfy { !$0.interval.isEmpty && !$0.interval.unicodeScalars.contains("\u{2068}") }, "\(answers.map(\.interval))")
        let firstCard = review.study?.card?.id
        let eventsBefore = reviewedEvents()
        await review.answer(.again)
        check("an answer lands in Anki's review log", (fakeReviews().last?["rating"] as? String) == "again"
              && (fakeReviews().last?["cardId"] as? String) == firstCard, "\(fakeReviews())")
        check("an answer is logged for Stats", reviewedEvents() == eventsBefore + 1)
        check("the counts update after an answer", review.study?.counts.learning == 1, "\(String(describing: review.study?.counts))")
        check("Again brings the card back in Anki's order", review.study?.card?.id == firstCard)
        await review.undo()
        check("undo takes the answer back in Anki", fakeReviews().isEmpty && reviewedEvents() == eventsBefore
              && review.study?.counts.learning == 0 && review.study?.answered == 0, "\(fakeReviews())")
        // Keys: plain keys never reach the menu bar, so the study screen reads them itself.
        check("study keys mean what they do in Anki",
              ReviewModel.studyKey(" ", showsAnswer: false, isEscape: false) == .reveal
              && ReviewModel.studyKey("2", showsAnswer: true, isEscape: false) == .answer(.hard)
              && ReviewModel.studyKey("4", showsAnswer: true, isEscape: false) == .answer(.easy)
              && ReviewModel.studyKey("1", showsAnswer: false, isEscape: false) == nil
              && ReviewModel.studyKey(" ", showsAnswer: true, isEscape: false) == .answer(.good)
              && ReviewModel.studyKey("R", showsAnswer: true, isEscape: false) == .replay
              && ReviewModel.studyKey("x", showsAnswer: true, isEscape: true) == .back)
        func press(_ key: String, code: UInt16) async {
            NSApp.activate()
            Background.mainWindow?.makeKeyAndOrderFront(nil)
            Background.mainWindow?.makeFirstResponder(nil)
            guard let window = Background.mainWindow,
                  let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                               windowNumber: window.windowNumber, context: nil, characters: key,
                                               charactersIgnoringModifiers: key, isARepeat: false, keyCode: code) else { return }
            NSApp.postEvent(event, atStart: false)
            for _ in 0..<30 { try? await Task.sleep(nanoseconds: 50_000_000) }
        }
        try? await Task.sleep(nanoseconds: 300_000_000)
        check("the question side plays no audio, and R can't play it",
              review.lastPlayed.isEmpty && ReviewModel.studyKey("r", showsAnswer: false, isEscape: false) == nil)
        await press(" ", code: 49)
        check("Space shows the answer", review.study?.showsAnswer == true)
        check("showing the answer plays the card's audio", review.lastPlayed == (review.study?.card?.sounds ?? ["?"]),
              "\(review.lastPlayed)")
        let beforeKey = fakeReviews().count
        await press("3", code: 20)
        check("3 answers Good after the card is flipped", fakeReviews().count == beforeKey + 1
              && (fakeReviews().last?["rating"] as? String) == "good", "\(fakeReviews().count - beforeKey) answers")
        await review.undo()
        // A sync (or 10 minutes) makes Anki's answer token stale: answering still works.
        review.reveal()
        await review.sync()
        let beforeSync = fakeReviews().count
        await review.answer(.hard)
        check("the answer shows which key went to Anki", review.confirmation?.rating == .hard && review.pressed == nil)
        check("a card flipped before a sync can still be answered", fakeReviews().count == beforeSync + 1 && review.problem == nil,
              review.problem ?? "")
        await review.undo()
        check("Anki's refusals say what to do",
              ReviewModel.explain("Use reviewer.answer for the active GUI card.").contains("Reload Card")
              && ReviewModel.explain("Something else.") == "Something else.")
        for _ in 0..<due + 2 where review.study?.card != nil {
            review.reveal()
            await review.answer(.good)
        }
        check("the queue ends with All done", review.study?.isDone == true && review.study?.answered == due, "\(String(describing: review.study?.answered))")
        check("every answer was logged", reviewedEvents() == eventsBefore + due)
        review.stop()
        check("Back to Decks leaves studying", !review.isStudying)

        // Audio and pictures come from the note, not from Anki's placeholders.
        let noteJSON = #"{"id":"1","noteType":{"id":"1","name":"Kkul Korean"},"fields":{"Korean":"사과","Audio":"[sound:a.wav]","Sentence":"x [sound:b.mp3]"}}"#
        if let note = try? JSONDecoder().decode(AnkiReview.Note.self, from: Data(noteJSON.utf8)) {
            check("card audio comes in field order", ReviewModel.sounds(in: note) == ["a.wav", "b.mp3"])
        }
        check("Anki's sound placeholders are counted and hidden",
              ReviewModel.placeholders(in: "x[anki:play:q:0][anki:play:q:1]", side: "q") == 2
              && ReviewModel.displayHTML("a[anki:play:a:0]b") == "ab")
        check("local pictures are found, web ones left alone",
              ReviewModel.pictureFiles(in: #"<img src="cat.jpg"><img src="https://x/y.png"><img class="p" src="cat.jpg">"#) == ["cat.jpg"])

        // Folders in the deck list: a closed folder hides everything inside it.
        let names = ["A", "A::B", "A::B::C", "A::D", "E"]
        check("closed folders hide their subdecks", ReviewModel.visible(names, expanded: []) == ["A", "E"]
              && ReviewModel.visible(names, expanded: ["A"]) == ["A", "A::B", "A::D", "E"]
              && ReviewModel.visible(names, expanded: ["A", "A::B"]) == names
              && ReviewModel.visible(names, expanded: ["A::B"]) == ["A", "E"])
        review.collapseAll()
        check("Collapse All shows only top-level decks", review.visibleDecks.allSatisfy { $0.depth == 0 } && review.visibleDecks.contains { $0.name == "Korean" })
        review.selectedDeck = "Korean::Vocab"
        review.setExpanded(true, "Korean")
        check("opening a folder shows its decks", review.visibleDecks.contains { $0.name == "Korean::Vocab" })
        review.setExpanded(false, "Korean")
        check("closing a folder selects it instead of a hidden deck", review.selectedDeck == "Korean" && !review.visibleDecks.contains { $0.name == "Korean::Vocab" })
        review.expandAll()
        check("Expand All shows every deck", review.visibleDecks.count == review.decks.count)

        // Sync with AnkiWeb, through Anki.
        func syncCount() -> Int {
            ((try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "/tmp/Kkul-fake-anki.json")))) as? [String: Any])?["syncs"] as? Int ?? -1
        }
        let syncsBefore = syncCount()
        await review.sync()
        let syncs = syncCount()
        if case .done = review.syncStatus {
            check("Sync asks Anki to sync once and finishes", syncs == syncsBefore + 1, "\(syncsBefore) → \(syncs)")
        } else {
            check("Sync asks Anki to sync once and finishes", false, "\(review.syncStatus)")
        }

        // Anki closed: the review area shows the fix.
        let address = model.anki.address
        model.anki.address = "http://127.0.0.1:1"
        await review.refresh()
        check("with Anki closed, Review says to open Anki", review.availability == .ankiNotOpen, "\(review.availability)")
        await review.sync()
        check("syncing with Anki closed says so", review.syncStatus == .failed("Anki isn't open."), "\(review.syncStatus)")
        model.anki.address = address
        await review.refresh()
        check("Review comes back when Anki answers", review.availability == .ready)
        model.page = .mine
    }

    /// S-006, S-007, S-008 against the fake AnkiConnect, whose state tools/fake-anki.py writes to /tmp.
    private static func addToAnkiChecks(_ model: AppModel) async {
        let terms = #"[["친구","","명사 초급","",0,["friend","fellow; dude"],3,"초급"],["가꾸다","","동사 중급","",0,["가꾸다","cultivate; grow","adorn"],4,"중급"],["그리움","","명사 고급","",0,["longing; yearning"],5,"고급"]]"#
        guard let zip = makeSampleZip(name: "sample2", title: "Sample 2", terms: terms) else { return check("second sample zip", false) }
        model.library.importFiles([zip])
        for _ in 0..<100 where !model.library.jobs.isEmpty { try? await Task.sleep(for: .seconds(0.1)) }
        let text = "친구랑 꽃을 가꿔요. 그리움이 커요."
        func find() async -> [Word] {
            model.newText()
            model.draft = text
            model.findWords()
            for _ in 0..<100 where model.isFinding || model.currentSession == nil || model.isCheckingAnki {
                try? await Task.sleep(for: .seconds(0.1))
            }
            try? await Task.sleep(for: .seconds(0.3))
            return model.currentSession?.sortedWords ?? []
        }
        var words = await find()
        check("three new words to add", words.map(\.korean) == ["친구", "가꾸다", "그리움"] && words.allSatisfy { $0.wordStatus == .new },
              "\(words.map { "\($0.korean) \($0.status)" })")
        guard words.count == 3 else { return }
        for _ in 0..<50 where model.isFindingPictures { try? await Task.sleep(for: .seconds(0.1)) }
        check("new words get a picture from Pixabay", words.allSatisfy { $0.pictureURL.hasSuffix(".png") }, "\(words.map(\.pictureURL))")
        // Pixabay's links expire in about a day: the picture is kept on this Mac right away.
        let kept = Store.picturesURL.appending(path: "\(words[1].uid.uuidString).png")
        for _ in 0..<50 where !FileManager.default.fileExists(atPath: kept.path) { try? await Task.sleep(for: .seconds(0.1)) }
        check("a found picture is kept on this Mac", FileManager.default.fileExists(atPath: kept.path), kept.path)
        // A picture never kept whose link has expired gets a fresh link, not an endless spinner.
        let expired = words[2]
        PictureStore.shared.remove(expired.uid)
        expired.pictureURL = "http://127.0.0.1:18765/expired/link.png"
        let refreshed = await PictureStore.shared.localFile(for: expired, finder: model.pictureFinder)
        check("an expired picture link is replaced with a fresh one", refreshed != nil && expired.pictureURL.contains("/img/"), expired.pictureURL)
        let image = await PictureStore.shared.image(for: expired, maxPixel: 64, finder: model.pictureFinder)
        check("a kept picture loads, downsampled", image.map { max($0.size.width, $0.size.height) <= 64 } == true, "\(String(describing: image?.size))")
        model.removePicture(words[0])
        check("removing a picture deletes the kept file",
              !FileManager.default.fileExists(atPath: Store.picturesURL.appending(path: "\(words[0].uid.uuidString).png").path))
        model.setTicked(false, words[2])
        words[1].shortTranslation = "grow (plants)"
        check("Add to Anki counts the ticked words", model.wordsToAdd.count == 2 && model.addBlocker == nil, model.addBlocker ?? "")
        model.addToAnki()
        for _ in 0..<100 where model.isAdding || model.addSummary == nil { try? await Task.sleep(for: .seconds(0.1)) }
        check("adding says what happened", model.addSummary == "Added 2 words to Korean::Kkul.", model.addSummary ?? "nil")
        check("added words are marked added with their note id", words[0].wordStatus == .added && words[0].ankiNoteID > 0)
        // S-033: the study log behind the Stats page.
        check("adding words logs them for Stats", studyEvents(model, .added).contains { $0.ref == words[0].uid.uuidString && $0.subject == "친구" })
        let state = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "/tmp/Kkul-fake-anki.json")))) as? [String: Any] ?? [:]
        let models = state["models"] as? [String: [String]] ?? [:]
        let decks = state["decks"] as? [String] ?? []
        let notes = (state["notes"] as? [[String: Any]] ?? []).filter { ($0["model"] as? String) == NoteType.name }
        check("the Kkul Korean note type was created", models[NoteType.name] == NoteType.fields)
        check("the three level decks were created", Set(decks).isSuperset(of: WordLevel.allCases.map { "Korean::Kkul::\($0.deckName)" }))
        let friend = notes.first { (($0["fields"] as? [String: String])?["Korean"]) == "친구" }
        let grow = notes.first { (($0["fields"] as? [String: String])?["Korean"]) == "가꾸다" }
        check("each note goes into its level deck", friend?["deck"] as? String == "Korean::Kkul::1 Beginner"
              && grow?["deck"] as? String == "Korean::Kkul::2 Intermediate")
        check("notes are tagged kkul and their level", (grow?["tags"] as? [String]) == ["kkul", "kkul::intermediate"])
        check("an edited short translation goes to Anki", (grow?["fields"] as? [String: String])?["ShortTranslation"] == "grow (plants)")
        check("the sentence bolds the form", (grow?["fields"] as? [String: String])?["Sentence"] == "친구랑 꽃을 <b>가꿔요</b>.")
        check("an unticked word is not added", notes.count == 2)
        let media = state["media"] as? [String: Int] ?? [:]
        let pictures = notes.map { (($0["fields"] as? [String: String])?["Picture"] ?? "") }
        check("a picture goes on the card, and a removed one doesn't",
              Set(pictures) == ["", pictures.first { !$0.isEmpty } ?? "missing"] && pictures.contains { $0.hasPrefix("<img src=\"kkul_") }, "\(pictures)")
        check("each note gets Korean audio", notes.allSatisfy { (($0["fields"] as? [String: String])?["Audio"] ?? "").hasPrefix("[sound:kkul_") }
              && media.filter { $0.key.hasSuffix(".m4a") }.count >= 2 && media.filter { $0.key.hasSuffix(".m4a") }.values.allSatisfy { $0 > 1_000 }, "\(media)")
        words = await find()
        check("the same text again finds no new words to add", model.wordsToAdd.isEmpty,
              "\(words.map { "\($0.korean) \($0.status) \($0.isTicked)" })")
        check("a skipped word stays unticked in a later session", words.first { $0.korean == "그리움" }?.isTicked == false)
        await wordStateChecks(model)
        if let longing = words.first(where: { $0.korean == "그리움" }) { model.setTicked(true, longing) }
        check("ticking it again forgets the skip", model.skippedWords().isEmpty)
        // S-012: a new level moves the card to that level's deck.
        if let longing = words.first(where: { $0.korean == "그리움" }) {
            model.setLevel(.beginner, longing)
            model.addToAnki()
            for _ in 0..<100 where model.isAdding { try? await Task.sleep(for: .seconds(0.1)) }
            let after = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "/tmp/Kkul-fake-anki.json")))) as? [String: Any] ?? [:]
            let note = (after["notes"] as? [[String: Any]] ?? []).first { (($0["fields"] as? [String: String])?["Korean"]) == "그리움" }
            check("changing a word's level sends it to that deck", note?["deck"] as? String == "Korean::Kkul::1 Beginner", "\(note?["deck"] ?? "none")")
        }
        // Remove from Anki: undo the add for this text's words.
        do {
            let toRemove = model.wordsToRemove
            let ids = Set(toRemove.map(\.ankiNoteID))
            check("words Kkul added can be removed", !toRemove.isEmpty && model.removeBlocker == nil, model.removeBlocker ?? "")
            model.removeFromAnki()
            for _ in 0..<100 where model.isRemoving { try? await Task.sleep(for: .seconds(0.1)) }
            let after = (try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "/tmp/Kkul-fake-anki.json")))) as? [String: Any] ?? [:]
            let stillThere = (after["notes"] as? [[String: Any]] ?? []).filter { ids.contains($0["id"] as? Int ?? -1) }
            check("removing words deletes their notes from Anki", stillThere.isEmpty, "\(stillThere.count) left")
            let removedRefs = Set(toRemove.map(\.uid.uuidString))
            check("removing words from Anki takes them out of Stats", !studyEvents(model, .added).contains { removedRefs.contains($0.ref) })
            // S-039: statuses follow the same flow.
            check("removing words from Anki takes them back to Seen",
                  toRemove.allSatisfy { model.words.state($0.korean) == .seen }, "\(toRemove.map { "\($0.korean) \(model.words.state($0.korean))" })")
            check("removed words can be added again", toRemove.allSatisfy { $0.wordStatus == .new && $0.ankiNoteID == 0 && $0.isTicked }
                  && model.wordsToRemove.isEmpty && model.addBlocker == nil, model.addSummary ?? "")
        }
        // S-036: hover lookup reads the word under the pointer and adds it from the popup.
        do {
            let panel = LookupPanel()
            model.lookup.preview(HoverLookup.sample)
            panel.present(LookupPopup(lookup: model.lookup).environment(model), over: CGRect(x: 400, y: 400, width: 60, height: 20), below: false)
            check("the hover popup opens with its content, above the word",
                  panel.isVisible && panel.frame.width > Layout.lookupWidth && panel.frame.minY > (NSScreen.screens.first?.frame.maxY ?? 0) - 400,
                  "\(panel.frame)")
            panel.dismiss()
            model.lookup.preview(nil)
        }
        check("hover lookup finds the eojeol under the pointer", HoverText.chunk(in: "친구랑 꽃을 가꿔요.", at: 8)?.chunk == "가꿔요")
        if let store = try? DictionaryStore(url: model.library.url) {
            let found = (try? WordFinder(store: store).lookup("가꿔요", sentence: "친구랑 꽃을 가꿔요.")) ?? []
            check("hover lookup reads a conjugated word as its dictionary form", found.first?.korean == "가꾸다", "\(found.map(\.korean))")
            let school = (try? WordFinder(store: store).lookup("학교에서", sentence: "학교에서 공부해요.")) ?? []
            if let word = school.first {
                let problem = await model.addLookedUpWord(word, sentence: "학교에서 공부해요.")
                let lookups = ((try? model.container.mainContext.fetch(FetchDescriptor<MiningSession>())) ?? []).filter(\.isLookups)
                let added = lookups.first?.words.first { $0.korean == "학교" }
                check("a looked-up word goes to Anki and into today's looked-up text",
                      problem == nil && lookups.count == 1 && added?.wordStatus == .added && added?.ankiNoteID ?? 0 > 0, problem ?? "")
                check("a looked-up word counts in Stats", studyEvents(model, .added).contains { $0.ref == added?.uid.uuidString })
            }
        }
        // S-015: renamed decks are used for new notes and for the Already in Anki search.
        model.anki.folderDeck = "Vocab Miner"
        check("renamed decks are used", model.anki.deck(for: .advanced) == "Korean::Vocab Miner::3 Advanced")
        model.anki.folderDeck = "Kkul"
        // S-014: sessions can be opened again and deleted without touching Anki.
        let sessions = (try? model.container.mainContext.fetch(FetchDescriptor<MiningSession>())) ?? []
        check("each Find Words keeps a session", sessions.count >= 3, "\(sessions.count)")
        let mined = sessions.filter { !$0.isLookups }
        check("each Find Words is logged for Stats", studyEvents(model, .mined).count == mined.count,
              "\(studyEvents(model, .mined).count) of \(mined.count)")
        let historyBefore = studyEvents(model).count
        if let first = sessions.first {
            model.open(first)
            check("opening a session shows it on the Mine page", model.currentSessionID == first.uid && model.page == .mine)
            let noteCount = ((try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "/tmp/Kkul-fake-anki.json")))) as? [String: Any])?["notes"] as? [Any]
            model.deleteSession(first)
            let after = ((try? JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: "/tmp/Kkul-fake-anki.json")))) as? [String: Any])?["notes"] as? [Any]
            check("deleting a session leaves Anki alone", model.currentSessionID == nil && noteCount?.count == after?.count)
            check("deleting a session keeps its history in Stats", studyEvents(model).count == historyBefore)
        }
        // S-033: an empty log is rebuilt from the store once.
        do {
            let context = model.container.mainContext
            for event in studyEvents(model) { context.delete(event) }
            try? context.save()
            model.backfillStudyLogIfNeeded()
            let sessionsLeft = (try? context.fetch(FetchDescriptor<MiningSession>())) ?? []
            let inAnki = sessionsLeft.flatMap(\.words).filter { $0.wordStatus == .added }
            check("an empty study log is rebuilt from texts and words", studyEvents(model, .mined).count == sessionsLeft.filter { !$0.isLookups }.count
                  && studyEvents(model, .added).count == inAnki.count && !inAnki.isEmpty,
                  "\(studyEvents(model, .mined).count) texts, \(studyEvents(model, .added).count) of \(inAnki.count) words")
            let added = studyEvents(model, .added).first
            let word = inAnki.first { $0.uid.uuidString == added?.ref }
            check("a rebuilt word is dated by its Anki note", word.flatMap { StudyStats.date(fromAnkiNoteID: $0.ankiNoteID) } == added?.date
                  || (word.map { StudyStats.date(fromAnkiNoteID: $0.ankiNoteID) == nil } == true && added?.date == word?.createdAt))
        }
        // S-018: a subtitle file opens as its spoken lines.
        let srt = URL(fileURLWithPath: "/tmp/Kkul-selftest.srt")
        try? "1\n00:00:01,000 --> 00:00:02,000\n<i>친구랑 꽃을 가꿔요.</i>\n".write(to: srt, atomically: true, encoding: .utf8)
        model.open(srt)
        check("a subtitle file opens as its spoken lines", model.draft == "친구랑 꽃을 가꿔요." && model.currentSessionID == nil, model.draft)
        // S-022: a picture's Korean becomes the text to mine.
        if let png = Self.picturePNG("그리움이 커요.\n친구가 그리워요.") {
            model.readPicture(png)
            for _ in 0..<100 where model.isReadingPicture { try? await Task.sleep(for: .seconds(0.1)) }
            check("a picture's Korean becomes the text", model.draft == "그리움이 커요.\n친구가 그리워요." && model.sourcePicture != nil, model.draft)
            model.findWords()
            for _ in 0..<100 where model.isFinding || model.currentSession == nil { try? await Task.sleep(for: .seconds(0.1)) }
            check("words are found in a picture", model.currentSession?.sortedWords.contains { $0.korean == "그리움" } == true
                  && model.currentSession?.sortedWords.first?.sentence == "그리움이 커요.")
        }
        if let blank = Self.picturePNG("Hello") {
            model.readPicture(blank)
            for _ in 0..<100 where model.isReadingPicture { try? await Task.sleep(for: .seconds(0.1)) }
            check("a picture without Korean says so", model.findError == "No Korean text found in this picture.", model.findError ?? "nil")
            model.newText()
        }
        // S-020: importing a folder takes its dictionaries and skips zips of zips.
        let folder = URL(fileURLWithPath: "/tmp/Kkul-selftest-folder")
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let one = makeSampleZip(name: "folder1", title: "Folder Dictionary") {
            try? FileManager.default.copyItem(at: one, to: folder.appending(path: "folder1.zip"))
            try? FileManager.default.copyItem(at: one, to: folder.appending(path: "inner.zip"))
            let bundle = Process()
            bundle.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
            bundle.arguments = ["-qj", folder.appending(path: "bundle.zip").path, folder.appending(path: "inner.zip").path]
            try? bundle.run()
            bundle.waitUntilExit()
            try? FileManager.default.removeItem(at: folder.appending(path: "inner.zip"))
            let before3 = model.library.dictionaries.count
            model.library.importFolder(folder)
            for _ in 0..<100 where !model.library.jobs.isEmpty { try? await Task.sleep(for: .seconds(0.1)) }
            check("Import from Yomichan Folder takes each dictionary and skips bundles",
                  model.library.dictionaries.count == before3 + 1 && model.library.jobs.isEmpty)
            model.library.importFolder(folder)
            check("importing the folder again skips what is already imported", model.library.jobs.isEmpty)
            if let added = model.library.dictionaries.first(where: { $0.title == "Folder Dictionary" }) { model.library.remove(added) }
        }
        // S-016: every action is in the menu bar with its shortcut.
        let items = NSApp.mainMenu?.items.flatMap { $0.submenu?.items ?? [] } ?? []
        let expected: [(String, String)] = [("Find Words", "\r"), ("Add to Anki", "\r"), ("New Text", "n"),
                                            ("Open Subtitles or Picture…", "o"), ("Import Dictionary…", "i"), ("Show Details", "i")]
        let missing = expected.filter { name, key in !items.contains { $0.title == name && $0.keyEquivalent.lowercased() == key } }
        check("every action is in the menu bar with its shortcut", missing.isEmpty, "\(missing.map(\.0))")
        // S-017: Services > Mine in Kkul finds the words in the selected text.
        let board = NSPasteboard(name: NSPasteboard.Name("kkul-selftest"))
        board.clearContents()
        board.setString("친구랑 꽃을 가꿔요.", forType: .string)
        var serviceError: NSString?
        ServiceProvider.shared.mineText(board, userData: nil, error: &serviceError)
        for _ in 0..<100 where model.isFinding || model.currentSession == nil { try? await Task.sleep(for: .seconds(0.1)) }
        check("Services > Mine in Kkul finds the words in selected text",
              serviceError == nil && model.currentSession?.sortedWords.map(\.korean).contains("가꾸다") == true)
        if let sample = model.library.dictionaries.first(where: { $0.title == "Sample 2" }) { model.library.remove(sample) }
    }

    /// Black text on white as PNG data, like a subtitle screenshot.
    private static func picturePNG(_ text: String) -> Data? {
        let size = NSSize(width: 900, height: 300)
        let image = NSImage(size: size)
        image.lockFocus()
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        (text as NSString).draw(in: NSRect(x: 40, y: 40, width: 820, height: 220),
                                withAttributes: [.font: NSFont.systemFont(ofSize: 44), .foregroundColor: NSColor.black])
        image.unlockFocus()
        guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }

    /// A two-word Yomichan zip in /tmp, made with /usr/bin/zip.
    /// Download Dictionaries: a file from Kkul's selection is checked against its checksum and added,
    /// a file that doesn't match is thrown away. From a folder in /tmp, never the network.
    private static func downloadChecks(_ model: AppModel) async {
        let library = model.library
        let downloads = model.downloads
        check("Kkul's selection offers an English dictionary, ticked",
              DictionaryCatalog.items.contains { $0.kind == .translations && !$0.japanese && $0.isRecommended })
        check("every dictionary in the selection has a checksum and a license",
              DictionaryCatalog.items.allSatisfy { $0.sha256.count == 64 && !$0.license.isEmpty && $0.bytes > 0 })
        guard let zip = makeSampleZip(name: "download", title: "Download Sample"),
              let data = try? Data(contentsOf: zip) else {
            check("a sample download can be made", false)
            return
        }
        let folder = zip.deletingLastPathComponent()
        let sha = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        func item(_ sha256: String) -> DictionaryCatalog.Item {
            DictionaryCatalog.Item(title: "Download Sample", file: zip.lastPathComponent, kind: .translations, japanese: false,
                                   purpose: "", source: "Kkul", license: "none", bytes: data.count, sha256: sha256, isRecommended: true)
        }
        downloads.sourceFolder = folder
        defer { downloads.sourceFolder = nil }

        downloads.download([item(String(repeating: "0", count: 64))])
        await downloads.finish()
        check("a download that doesn't match its checksum is thrown away",
              downloads.state(of: item(sha)) == .failed(DictionaryDownloads.DownloadError.checksum.localizedDescription)
                && !library.dictionaries.contains { $0.title == "Download Sample" },
              "\(String(describing: downloads.state(of: item(sha))))")

        downloads.download([item(sha)])
        await downloads.finish()
        for _ in 0..<100 where !library.jobs.isEmpty { try? await Task.sleep(for: .seconds(0.1)) }
        check("a downloaded dictionary is checked and added", downloads.isAdded(item(sha)) && downloads.state(of: item(sha)) == nil,
              "\(library.jobs.map { $0.error ?? "running" })")
        if let added = library.dictionaries.first(where: { $0.title == "Download Sample" }) { library.remove(added) }
    }

    private static func makeSampleZip(
        name: String = "sample", title: String = "Sample",
        terms: String = #"[["먹다","","동사 초급","",0,["먹다","eat"],1,"초급"],["학교","","명사 초급","",0,["school"],2,"초급"]]"#
    ) -> URL? {
        let dir = URL(fileURLWithPath: "/tmp/Kkul-selftest-\(name)")
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let index = #"{"title":"\#(title)","format":3,"revision":"1"}"#
        do {
            try index.write(to: dir.appending(path: "index.json"), atomically: true, encoding: .utf8)
            try terms.write(to: dir.appending(path: "term_bank_1.json"), atomically: true, encoding: .utf8)
        } catch { return nil }
        let zip = URL(fileURLWithPath: "/tmp/Kkul-selftest-\(name).zip")
        try? FileManager.default.removeItem(at: zip)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.arguments = ["-qr", zip.path, "."]
        process.currentDirectoryURL = dir
        guard (try? process.run()) != nil else { return nil }
        process.waitUntilExit()
        return process.terminationStatus == 0 ? zip : nil
    }

    private static func check(_ name: String, _ ok: Bool, _ detail: String = "") {
        count += 1
        if !ok { failures += 1 }
        print(ok ? "PASS \(name)" : "FAIL \(name)\(detail.isEmpty ? "" : ": \(detail)")")
    }

    /// Quits through NSApp.terminate, never exit(), and closes sheets first:
    /// an open sheet refuses terminate, and the run would wait forever.
    static func finish(code: Int32) {
        exitCode = code
        for window in NSApp.windows { if let sheet = window.attachedSheet { window.endSheet(sheet) } }
        NSApp.terminate(nil)
    }
}
