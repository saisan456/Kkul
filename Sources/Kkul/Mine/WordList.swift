import KkulKit
import SwiftData
import SwiftUI

/// The words found in one session, grouped by level.
struct WordList: View {
    @Environment(AppModel.self) private var model
    let session: MiningSession
    @FocusState private var listFocused: Bool

    var body: some View {
        @Bindable var model = model
        /// Find Words just made this list: play the honey sweep once.
        let reveals = model.revealSessionID == session.uid
        let words = session.sortedWords
        let visible = words.filter { $0.wordStatus != .alreadyInAnki }
        let known = words.filter { $0.wordStatus == .alreadyInAnki }
        VStack(spacing: 0) {
            if !model.showsTextColumn {
                TextPreview(session: session, reveals: reveals)
                Divider()
            }
            if let problem = model.pictureProblem, words.contains(where: { $0.wordStatus == .new }) {
                HStack(spacing: Space.md) {
                    Image(systemName: "photo").foregroundStyle(.secondary)
                    Text(problem).foregroundStyle(.secondary)
                    Spacer()
                    SettingsLink { Text("Open Settings") }
                }
                .padding(.horizontal, Space.margin)
                .padding(.vertical, Space.sm)
                Divider()
            }
            if words.contains(where: { $0.wordStatus == .notChecked }) {
                NotCheckedBanner()
                Divider()
            }
            WordRows(session: session)
            .honeySelectionEmphasized(listFocused)
            .focused($listFocused)
            // Back on Mine: ↑ ↓ and Space work at once.
            .onPageShown { listFocused = true }
            // Texts mined before word statuses get their reading now (S-039).
            .task(id: session.uid) { await model.ensureReading(session) }
            .onAppear {
                if reveals {
                    Task {
                        try? await Task.sleep(for: .seconds(Motion.Beat.linger / 2))
                        if model.revealSessionID == session.uid { model.revealSessionID = nil }
                    }
                }
                // Keyboard flow: after Find Words, ↑↓ move, Space ticks, Return edits, ⇧⌘↩ adds.
                listFocused = true
                if model.selection == nil { model.selection = visible.first?.uid }
            }
            .onKeyPress(.space) {
                guard model.page == .mine, let word = selectedWord, word.wordStatus != .added else { return .ignored }
                model.setTicked(!word.isTicked, word)
                return .handled
            }
            .onKeyPress(.return) {
                guard model.page == .mine, model.editingWordID == nil, let word = selectedWord, word.wordStatus != .added else { return .ignored }
                model.editingWordID = word.uid
                return .handled
            }
            .overlay {
                if visible.isEmpty {
                    let none = known.isEmpty
                    MascotEmptyState(mood: none ? .searching : .proud,
                                     title: none ? "No words found" : "You know every word here!",
                                     message: none ? "None of this text's words are in your dictionaries."
                                         : known.count == 1 ? "Its one word is already in your Anki deck."
                                         : "All \(known.count) words are already in your Anki deck.") {
                        Button { model.newText() } label: { ShortcutLabel("New Text", keys: "⌘N") }
                            .buttonStyle(.honeyProminent)
                            .help("Paste a new text (⌘N)")
                    }
                }
            }
            Divider()
            AddFooter()
        }
        .overlay { DripLayer() }
    }

    private var selectedWord: Word? {
        session.words.first { $0.uid == model.selection }
    }
}

/// The list itself, a view of its own: the focus lives in WordList, so a tab switch (focus
/// moving) never rebuilds the rows. After Find Words the rows reveal one after another behind
/// the sweep. Only their look waits: arrows and Space work at once.
private struct WordRows: View {
    @Environment(AppModel.self) private var model
    let session: MiningSession
    @State private var showsUnknown = false
    @State private var showsKnown = false

    var body: some View {
        @Bindable var model = model
        let words = session.sortedWords
        let visible = words.filter { $0.wordStatus != .alreadyInAnki }
        let known = words.filter { $0.wordStatus == .alreadyInAnki }
        let reveals = model.revealSessionID == session.uid
        // Rows reveal in the order they're shown, level by level.
        let order = Dictionary(WordLevel.allCases.flatMap { level in visible.filter { $0.wordLevel == level } }
            .enumerated().map { ($1.uid, $0) }, uniquingKeysWith: { a, _ in a })
        List(selection: $model.selection) {
            ForEach(WordLevel.allCases, id: \.self) { level in
                let group = visible.filter { $0.wordLevel == level }
                if !group.isEmpty {
                    Section {
                        ForEach(group) { word in
                            HoneySelectableRow { model.selection == word.uid } content: {
                                WordRow(word: word)
                            }
                            .reveal(index: order[word.uid] ?? 0, key: session.uid, after: Motion.Beat.sweep * 0.9, enabled: reveals)
                            .tag(word.uid)
                        }
                    } header: {
                        LevelHeader(level: level, count: group.count)
                            .contextMenu {
                                Button("Tick All in \(level.title)") { model.setTicked(true, level: level) }
                                Button("Untick All in \(level.title)") { model.setTicked(false, level: level) }
                            }
                    }
                }
            }
            GrammarInText(session: session)
            if !known.isEmpty {
                Section {
                    DisclosureGroup(isExpanded: $showsKnown) {
                        Text(known.map(\.korean).joined(separator: "  "))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    } label: {
                        Text("Already in Anki · \(known.count)")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Already in Anki, \(known.count) words")
                }
            }
            if !session.notInDictionary.isEmpty {
                Section {
                    DisclosureGroup(isExpanded: $showsUnknown) {
                        Text(session.notInDictionary.joined(separator: "  "))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    } label: {
                        Text("Not in Dictionary · \(session.notInDictionary.count)")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Not in Dictionary, \(session.notInDictionary.count) words")
                }
            }
        }
    }
}

/// Add to Anki, its progress, and what happened.
private struct AddFooter: View {
    @Environment(AppModel.self) private var model
    /// The full jar stays a moment after an add, then turns into Remove.
    @State private var holdsJar = false

    var body: some View {
        let count = model.wordsToAdd.count
        let addBlocker = model.addBlocker
        HStack(spacing: Space.md) {
            if model.isAdding || holdsJar {
                if model.isAdding {
                    Text("Making cards…")
                        .foregroundStyle(.secondary)
                } else if let summary = model.addSummary {
                    AddedNote(summary: summary)
                }
                Spacer()
                if model.isAdding {
                    Button("Cancel") { model.cancelAddingFlag?.set() }
                }
                HoneyJar(title: jarTitle, fill: jarFill, popTrigger: model.addCelebration)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { DripFrames.shared.jar = $0 }
            } else {
                if let summary = model.addSummary {
                    let problem = summary.contains("couldn't") || summary.hasPrefix("Unable")
                    if summary.hasPrefix("Added") {
                        AddedNote(summary: summary)
                    } else {
                        Label {
                            Text(summary).foregroundStyle(.secondary)
                        } icon: {
                            Image(systemName: problem ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                .symbolRenderingMode(problem ? .multicolor : .monochrome)
                                .foregroundStyle(Palette.accentText)
                        }
                        .transition(.opacity)
                    }
                    if !summary.hasPrefix("Removed") && !summary.hasPrefix("Unable") {
                        // A honey link: .link would draw the system's blue.
                        Button("Show in Anki") { model.showInAnki() }
                            .buttonStyle(.plain)
                            .foregroundStyle(Palette.accentText)
                            .help("Open the cards Kkul added today in Anki's browser")
                    }
                } else if model.anki.state == .ankiNotOpen {
                    AnkiNotOpenNote()
                } else if let blocker = addBlocker {
                    Text(blocker)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                let removable = model.wordsToRemove.count
                if count == 0 && removable > 0 {
                    // Everything ticked is in Anki: the button takes it back out.
                    if model.isRemoving { ProgressView().controlSize(.small) }
                    Button(removable == 1 ? "Remove 1 Word from Anki" : "Remove \(removable) Words from Anki",
                           systemImage: "arrow.uturn.backward") { model.confirmsRemovingWords = true }
                        .disabled(model.removeBlocker != nil)
                        .help(model.removeBlocker ?? "Delete the cards Kkul added for this text from Anki (⇧⌘⌫)")
                } else {
                    Button(count == 1 ? "Add 1 Word to Anki" : "Add \(count) Words to Anki") { model.addToAnki() }
                        .buttonStyle(.honeyProminent)
                        .disabled(addBlocker != nil)
                        .help(addBlocker ?? "Add the ticked words to \(model.anki.kkulDeck) (⇧⌘↩)")
                        // The drops aim here: the jar takes this button's place.
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { DripFrames.shared.jar = $0 }
                }
            }
        }
        .onChange(of: model.addCelebration) {
            guard !Motion.reduceMotion else { return }
            holdsJar = true
            let celebration = model.addCelebration
            Task {
                try? await Task.sleep(for: .seconds(Motion.Beat.linger / 2))
                if model.addCelebration == celebration { withAnimation(Motion.ui) { holdsJar = false } }
            }
        }
        .padding(.horizontal, Space.margin)
        .padding(.vertical, Space.md)
        .confirmationDialog(removeTitle, isPresented: Bindable(model).confirmsRemovingWords) {
            Button("Remove from Anki", role: .destructive) { model.removeFromAnki() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes the cards and any reviews you did on them. The words stay here, so you can add them again.")
        }
    }

    private var jarTitle: String {
        if model.isAdding { return "Adding \(model.addProgress.done) of \(model.addProgress.total)…" }
        return "Added \(model.lastAddedCount)"
    }

    /// Real progress, with a little honey in the bottom once the drops land.
    private var jarFill: Double {
        guard model.isAdding else { return 1 }
        let progress = Double(model.addProgress.done) / Double(max(model.addProgress.total, 1))
        return max(Self.puddle, progress)
    }

    private static let puddle = 0.18

    private var removeTitle: String {
        let n = model.wordsToRemove.count
        return n == 1 ? "Remove 1 word from Anki?" : "Remove \(n) words from Anki?"
    }
}

/// The footer while Anki is closed: the worried drop, what to do, and the
/// two ways to do it (owner's pick "5C"). The words wait in the list.
private struct AnkiNotOpenNote: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: Space.sm) {
            HoneyDrop(mood: .worried)
                .frame(width: Self.mascot, height: Self.mascot)
            Text("Anki isn't open. Open it and Kkul connects by itself.")
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
                .help("Your words wait here until Anki is open.")
            if model.anki.isAnkiInstalled {
                Button("Open Anki") { model.anki.openAnki() }
                    .help("Open Anki; Kkul connects when it's ready")
            }
            Button { model.retryAnki() } label: { ShortcutLabel("Retry", keys: "⌘R") }
                .help("Look for Anki again (⌘R)")
        }
    }

    private static let mascot: CGFloat = 28
}

/// Shown when Kkul couldn't ask Anki which words are already there.
private struct NotCheckedBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: Space.md) {
            Image(systemName: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
            Text("Not checked: open Anki to hide words you already have.")
                .foregroundStyle(.secondary)
            Spacer()
            if model.isCheckingAnki {
                ProgressView().controlSize(.small)
            }
            Button("Check Again") { Task { await model.checkAnki() } }
                .disabled(model.isCheckingAnki)
        }
        .padding(.horizontal, Space.margin)
        .padding(.vertical, Space.sm)
    }
}

/// The text on a narrow Mine page (S-040): its first line, underlined by status, with a Full
/// Text link right beside it that opens the whole text over the list, and the stage bar.
/// Right after Find Words a honey glow sweeps over it and the marks light up (owner's pick
/// "3C Honey sweep", 2026-11-21). Wide pages show the text in its own column instead.
private struct TextPreview: View {
    @Environment(AppModel.self) private var model
    let session: MiningSession
    /// Plays the sweep once, when the list first shows.
    let reveals: Bool
    @State private var sweep: CGFloat = -1
    @State private var marked = true

    var body: some View {
        @Bindable var model = model
        let reading = session.reading
        let before = session.createdAt
        let state: (String) -> WordKnowledge = { model.words.state($0, before: before) }
        HStack(spacing: Space.md) {
            HStack(spacing: Space.sm) {
                firstLine(reading, state: state)
                    .frame(minWidth: Space.section * 2, alignment: .leading)
                if reading != nil {
                    Button {
                        model.showsWholeText.toggle()
                    } label: {
                        HStack(spacing: Space.xs) {
                            Text("Full Text")
                            Image(systemName: "chevron.down").imageScale(.small)
                        }
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.accentText)
                        .fixedSize()
                    }
                    .buttonStyle(.plain)
                    .help("Show the whole text, colored by how well you know each word (⌥⌘T)")
                    .popover(isPresented: $model.showsWholeText, arrowEdge: .bottom) {
                        if let reading {
                            ReadingTextView(session: session, reading: reading)
                                .frame(width: Layout.fullTextPopover.width, height: Layout.fullTextPopover.height)
                                .environment(model)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let reading {
                let score = reading.comprehension(state: state)
                // As much of the score as fits: a narrow window keeps the first line readable.
                ViewThatFits(in: .horizontal) {
                    StageBar(score: score)
                    StageBar(score: score, detail: .bar)
                    StageBar(score: score, detail: .percent)
                }
                .layoutPriority(-1)
            }
            Button("Edit Text") { model.editText() }
                .fixedSize()
                .help("Change the text and find words again (⇧⌘E)")
            Button("New Text", systemImage: "square.and.pencil") { model.newText() }
                .labelStyle(.iconOnly)
                .help("Paste a new text (⌘N)")
        }
        .padding(.horizontal, Space.margin)
        .padding(.vertical, Space.sm)
        .onAppear {
            guard reveals, !Motion.reduceMotion else { return }
            marked = false
            sweep = -0.6
            withAnimation(Motion.sweep) { sweep = 0.999 } completion: { sweep = -1 }
            Task {
                try? await Task.sleep(for: .seconds(Motion.Beat.sweep / 3))
                marked = true
            }
        }
    }

    /// The first line, underlined, with the sweep over it.
    private func firstLine(_ reading: TextReading?, state: @escaping (String) -> WordKnowledge) -> some View {
        Group {
            if let reading, marked {
                Self.styled(reading, state: state, firstLineOnly: true)
            } else {
                Text(verbatim: session.title)
            }
        }
        .lineLimit(1)
        .truncationMode(.tail)
        .textRenderer(StatusUnderlines())
        .help(session.text)
        .overlay {
            GeometryReader { proxy in
                LinearGradient(colors: [Palette.accent.opacity(0), Palette.accent.opacity(0.45), Palette.accent.opacity(0)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: proxy.size.width * 0.6)
                    .offset(x: sweep * proxy.size.width * 1.1) // grid: ok animated sweep, not layout
                    .opacity(sweep > -1 && sweep < 1 ? 1 : 0)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .clipped()
    }

    /// The text with every word that isn't Known underlined in its status color.
    static func styled(_ reading: TextReading, state: (String) -> WordKnowledge, firstLineOnly: Bool) -> Text {
        var pieces: [Text] = []
        var byLine: [Int: [TextReading.Occurrence]] = [:]
        for occurrence in reading.occurrences { byLine[occurrence.sentence, default: []].append(occurrence) }
        for (index, sentence) in reading.sentences.enumerated() {
            let ns = sentence as NSString
            var cursor = 0
            for occurrence in (byLine[index] ?? []).sorted(by: { $0.start < $1.start }) where occurrence.start >= cursor && occurrence.end <= ns.length {
                if occurrence.start > cursor { pieces.append(Text(verbatim: ns.substring(with: NSRange(location: cursor, length: occurrence.start - cursor)))) }
                let chunk = ns.substring(with: occurrence.range)
                let shown = TextReading.displayState(of: occurrence, state: state)
                pieces.append(shown.isMarkedInText ? Text(verbatim: chunk).customAttribute(StatusUnderline(state: shown)) : Text(verbatim: chunk))
                cursor = occurrence.end
            }
            if cursor < ns.length { pieces.append(Text(verbatim: ns.substring(from: cursor))) }
            let endsLine = index < reading.lineEnds.count ? reading.lineEnds[index] : true
            if firstLineOnly && endsLine { break }
            if index < reading.sentences.count - 1 { pieces.append(Text(verbatim: endsLine ? "\n" : " ")) }
        }
        return join(pieces[...])
    }

    /// Joins pieces in halves, so a long text never nests deeply.
    private static func join(_ pieces: ArraySlice<Text>) -> Text {
        switch pieces.count {
        case 0: return Text(verbatim: "")
        case 1: return pieces[pieces.startIndex]
        default:
            let middle = pieces.startIndex + pieces.count / 2
            return Text("\(join(pieces[..<middle]))\(join(pieces[middle...]))")
        }
    }
}

private struct LevelHeader: View {
    let level: WordLevel
    let count: Int

    var body: some View {
        HStack(spacing: Space.sm) {
            LevelBadge(level: level)
            Text("\(count)")
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(level.title), \(count) words")
    }
}

/// A level as a colored capsule with its name, so it never rests on color alone.
struct LevelBadge: View {
    let level: WordLevel

    var body: some View {
        Text(level.title)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, Space.sm)
            .padding(.vertical, Space.xs / 2)
            .foregroundStyle(Palette.ink)
            .background(color, in: Capsule())
    }

    var color: Color {
        switch level {
        case .beginner: Palette.levelBeginner
        case .intermediate: Palette.levelIntermediate
        case .advanced: Palette.levelAdvanced
        }
    }
}

/// A sentence with the word's form in bold.
struct SentenceText: View {
    let sentence: String
    let form: String
    /// Start a few words before the form, so a one-line row always shows it.
    var around = false

    var body: some View {
        Text(attributed)
    }

    private var attributed: AttributedString {
        var shown = sentence
        if around, let range = sentence.range(of: form) {
            let before = sentence[..<range.lowerBound]
            let lead = 12
            if before.count > lead {
                let start = before.index(before.endIndex, offsetBy: -lead)
                let wordStart = before[start...].firstIndex(of: " ").map { before.index(after: $0) } ?? start
                shown = "…" + sentence[wordStart...]
            }
        }
        var text = AttributedString(shown)
        if !form.isEmpty, let range = text.range(of: form) {
            text[range].font = .body.bold()
            text[range].foregroundColor = .primary
        }
        return text
    }
}

/// The grammar this text uses, each linking to its Grammar page (S-026).
private struct GrammarInText: View {
    @Environment(AppModel.self) private var model
    @Query private var marks: [GrammarMark]
    @State private var isExpanded = true
    let session: MiningSession

    var body: some View {
        let matches = model.grammarMatches(for: session)
        if !matches.isEmpty {
            let statuses = Dictionary(marks.map { ($0.pointID, $0.grammarStatus) }, uniquingKeysWith: { a, _ in a })
            Section {
                DisclosureGroup(isExpanded: $isExpanded) {
                    ForEach(matches, id: \.pointID) { match in
                        if let point = AppModel.grammarPoint(match.pointID) {
                            let status = statuses[point.markID] ?? .new
                            let lesson = AppModel.catalog(AppModel.source(ofPoint: point.id)).shortLessonName(point.lesson)
                            Button { model.showGrammar(point.id) } label: {
                                HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
                                    GrammarMarkIcon(status: status)
                                    Text(point.title)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                        .frame(minWidth: Layout.grammarNameColumn.min, maxWidth: Layout.grammarNameColumn.max, alignment: .leading)
                                    SentenceText(sentence: match.sentence, form: match.excerpt, around: true)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Spacer(minLength: Space.sm)
                                    Text(lesson)
                                        .font(.callout)
                                        .foregroundStyle(.tertiary)
                                        .monospacedDigit()
                                }
                                .contentShape(Rectangle())
                                .opacity(status == .known ? 0.6 : 1)
                            }
                            .buttonStyle(.plain)
                            .help("Open \(point.title) in Grammar")
                            .accessibilityLabel("\(point.title), \(status.title), in: \(match.excerpt)")
                        }
                    }
                } label: {
                    Text("Grammar in This Text · \(matches.count)")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("Grammar in this text, \(matches.count) points")
            }
        }
    }
}
