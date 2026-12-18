import KkulKit
import SwiftUI

/// Mine's text, readable and linked to the words (S-040, owner's picks 2026-11-22 on the
/// three-column board: "Reading size", "Honey highlight", "Score card", "The whole box",
/// "Opens over the list", "Text link").
///
/// Wide windows show it as the left column, with the score card on top. Narrow windows fold it
/// back to one line above the words, with a Full Text link that opens it over the list.
/// Clicking a word in the text selects its row; selecting a row highlights the word in the text
/// and scrolls to it; the Sentence box in the details jumps to the sentence.

/// A request to bring a sentence of the text into view and flash it.
struct TextJump: Equatable {
    let sentence: Int
    let id = UUID()
}

extension AppModel {
    /// The sentence of the text where `word` first occurs.
    func sentenceIndex(of word: Word) -> Int? {
        guard let reading = word.session?.reading else { return nil }
        if let occurrence = reading.occurrences.first(where: { $0.lemmas.contains(word.korean) }) { return occurrence.sentence }
        return reading.sentences.firstIndex { !word.form.isEmpty && $0.contains(word.form) }
    }

    /// The Sentence box: bring the sentence into view (opening the full text when it's folded).
    func showSentence(of word: Word) {
        guard let index = sentenceIndex(of: word) else { return }
        if !showsTextColumn { showsWholeText = true }
        textJump = TextJump(sentence: index)
    }

    /// A word clicked in the text: select its row, if it has one.
    func selectWord(lemma: String) {
        guard let session = currentSession,
              let word = session.words.first(where: { $0.korean == lemma && $0.wordStatus != .alreadyInAnki }) else { return }
        selection = word.uid
    }
}

/// The left column on a wide Mine page: Edit Text and New Text, the score card, the text.
struct ReadingColumn: View {
    @Environment(AppModel.self) private var model
    let session: MiningSession

    var body: some View {
        let before = session.createdAt
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.md) {
                Text("Text")
                    .font(.headline)
                Spacer()
                Button("Edit Text") { model.editText() }
                    .help("Change the text and find words again (⇧⌘E)")
                Button("New Text", systemImage: "square.and.pencil") { model.newText() }
                    .labelStyle(.iconOnly)
                    .help("Paste a new text (⌘N)")
            }
            .padding(.horizontal, Space.lg)
            .padding(.vertical, Space.sm)
            if let reading = session.reading {
                ScoreCard(score: reading.comprehension { model.words.state($0, before: before) })
                    .padding(.horizontal, Space.lg)
                    .padding(.bottom, Space.sm)
                Divider()
                ReadingTextView(session: session, reading: reading)
            } else {
                Divider()
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

/// The text itself, a paragraph per line of the original, scrolling on its own.
struct ReadingTextView: View {
    @Environment(AppModel.self) private var model
    let session: MiningSession
    let reading: TextReading
    /// A click in the text selected the word: it's in view already, so don't scroll.
    @State private var selectedFromText = false
    @State private var flashed: Int?

    var body: some View {
        let paragraphs = Self.paragraphs(reading)
        let before = session.createdAt
        let selectedLemma = model.selection.flatMap { id in session.words.first { $0.uid == id }?.korean }
        let rows = Set(session.words.filter { $0.wordStatus != .alreadyInAnki }.map(\.korean))
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Space.sm) {
                    ForEach(paragraphs.indices, id: \.self) { index in
                        let sentences = paragraphs[index]
                        Self.paragraph(reading, sentences: sentences, selected: selectedLemma, rows: rows) {
                            model.words.state($0, before: before)
                        }
                        .font(.system(size: Self.readingSize))
                        .lineSpacing(Space.sm)
                        .textRenderer(StatusUnderlines())
                        .tint(.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Space.xs)
                        .padding(.vertical, Space.xs / 2)
                        .background(flashed.map { sentences.contains($0) } == true ? Surface.hero : .clear, in: .rounded(Radius.xs))
                        .id(index)
                    }
                }
                .padding(.horizontal, Space.md)
                .padding(.vertical, Space.md)
            }
            // Words in the text are links (kkul-word:<lemma>): a click selects the row.
            .environment(\.openURL, OpenURLAction { url in
                guard url.scheme == "kkul-word", let lemma = url.absoluteString.dropFirst("kkul-word:".count).removingPercentEncoding else {
                    return .systemAction
                }
                selectedFromText = true
                model.selectWord(lemma: lemma)
                return .handled
            })
            .onChange(of: model.selection) {
                defer { selectedFromText = false }
                guard !selectedFromText, let lemma = model.selection.flatMap({ id in session.words.first { $0.uid == id }?.korean }),
                      let sentence = reading.occurrences.first(where: { $0.lemmas.contains(lemma) })?.sentence,
                      let index = paragraphs.firstIndex(where: { $0.contains(sentence) }) else { return }
                withAnimation(Motion.ui) { proxy.scrollTo(index, anchor: .center) }
            }
            .onChange(of: model.textJump) { jump(model.textJump, paragraphs: paragraphs, proxy: proxy) }
            .onAppear { jump(model.textJump, paragraphs: paragraphs, proxy: proxy) }
        }
    }

    /// Scrolls to the sentence and flashes its paragraph.
    private func jump(_ jump: TextJump?, paragraphs: [[Int]], proxy: ScrollViewProxy) {
        guard let jump, let index = paragraphs.firstIndex(where: { $0.contains(jump.sentence) }) else { return }
        withAnimation(Motion.ui) { proxy.scrollTo(index, anchor: .center) }
        withAnimation(Motion.quick) { flashed = jump.sentence }
        Task {
            try? await Task.sleep(for: .seconds(Motion.Beat.linger / 2))
            withAnimation(Motion.ui) { if flashed == jump.sentence { flashed = nil } }
        }
    }

    /// Reading size: bigger than the list, like a book (owner's pick).
    static let readingSize: CGFloat = 16

    /// Sentences grouped into the lines of the original text.
    static func paragraphs(_ reading: TextReading) -> [[Int]] {
        var result: [[Int]] = []
        var current: [Int] = []
        for index in reading.sentences.indices {
            current.append(index)
            if index >= reading.lineEnds.count || reading.lineEnds[index] {
                result.append(current)
                current = []
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }

    /// One paragraph: every word that isn't Known underlined in its status color, the selected
    /// word on a honey highlight, and words with a row as links.
    static func paragraph(_ reading: TextReading, sentences: [Int], selected: String?, rows: Set<String>,
                          state: (String) -> WordKnowledge) -> Text {
        var pieces: [Text] = []
        var byLine: [Int: [TextReading.Occurrence]] = [:]
        for occurrence in reading.occurrences where sentences.contains(occurrence.sentence) {
            byLine[occurrence.sentence, default: []].append(occurrence)
        }
        for (position, index) in sentences.enumerated() {
            let ns = reading.sentences[index] as NSString
            var cursor = 0
            for occurrence in (byLine[index] ?? []).sorted(by: { $0.start < $1.start }) where occurrence.start >= cursor && occurrence.end <= ns.length {
                if occurrence.start > cursor { pieces.append(Text(verbatim: ns.substring(with: NSRange(location: cursor, length: occurrence.start - cursor)))) }
                var chunk = AttributedString(ns.substring(with: occurrence.range))
                if let lemma = occurrence.lemmas.first(where: rows.contains),
                   let url = URL(string: "kkul-word:" + (lemma.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? lemma)) {
                    chunk.link = url
                }
                let shown = TextReading.displayState(of: occurrence, state: state)
                let isSelected = selected.map(occurrence.lemmas.contains) ?? false
                pieces.append(Text(chunk).customAttribute(StatusUnderline(state: shown.isMarkedInText ? shown : nil, selected: isSelected)))
                cursor = occurrence.end
            }
            if cursor < ns.length { pieces.append(Text(verbatim: ns.substring(from: cursor))) }
            if position < sentences.count - 1 { pieces.append(Text(verbatim: " ")) }
        }
        return join(pieces[...])
    }

    /// Joins pieces in halves, so a long paragraph never nests deeply.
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
