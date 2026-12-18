import KkulKit
import SwiftData
import SwiftUI

/// Details of the selected word: every sense, form, pronunciation, sentence.
struct WordInspector: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let id = model.selection {
            // Fetches the one selected word, not every word ever found.
            // The Form is kept and refilled as the selection moves.
            SelectedWordDetails(id: id)
        } else {
            PickAWord()
        }
    }
}

private struct PickAWord: View {
    var body: some View {
        MascotEmptyState(mood: .awake, title: "Pick a word",
                         message: "Its card shows up here: translation, picture and sentence.") {
            KeyHint(text: "↑ ↓ to move")
        }
    }
}

private struct SelectedWordDetails: View {
    @Environment(AppModel.self) private var model
    @Query private var matches: [Word]
    static let pictureHeight: CGFloat = 180

    init(id: UUID) {
        var descriptor = FetchDescriptor<Word>(predicate: #Predicate { $0.uid == id })
        descriptor.fetchLimit = 1
        _matches = Query(descriptor)
    }

    var body: some View {
        if let word = matches.first {
            Form {
                Section {
                    Text(word.korean)
                        .font(.largeTitle.weight(.semibold))
                        .textSelection(.enabled)
                    LabeledContent("Level") {
                        if word.wordStatus == .added {
                            LevelBadge(level: word.wordLevel)
                        } else {
                            LevelMenu(word: word)
                        }
                    }
                    if !word.pronunciation.isEmpty, word.pronunciation != word.korean {
                        LabeledContent("Pronunciation", value: "[\(word.pronunciation)]")
                    }
                    if word.form != word.korean { LabeledContent("Form", value: word.form) }
                    if !word.partOfSpeech.isEmpty { LabeledContent("Part of speech", value: word.partOfSpeech) }
                    if word.frequencyRank > 0 { LabeledContent("Frequency rank", value: word.frequencyRank.formatted()) }
                }
                if !word.pictureURL.isEmpty {
                    PanelSection("Picture") {
                        WordPicture(word: word, maxSide: Self.pictureHeight * 2) {
                            ProgressView()
                        } missing: {
                            Label("The picture couldn't be loaded", systemImage: "photo.badge.exclamationmark")
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxHeight: Self.pictureHeight)
                        .clipShape(.rounded(Radius.sm))
                        .frame(maxWidth: .infinity)
                    }
                }
                PanelSection("Translation") {
                    ForEach(Array(word.senses.enumerated()), id: \.offset) { index, sense in
                        Text("\(index + 1). \(sense)").textSelection(.enabled)
                    }
                }
                if !word.japanese.isEmpty {
                    PanelSection("Japanese") {
                        Text(word.japanese).textSelection(.enabled)
                    }
                }
                PanelSection("Sentence") {
                    SentenceLink(word: word)
                }
                if !word.alternatives.isEmpty {
                    PanelSection("Could Also Be") {
                        Text(word.alternatives).textSelection(.enabled)
                    }
                }
            }
            .formStyle(.grouped)
        } else {
            PickAWord()
        }
    }
}

/// A section of the details panel, with the small grey header the system inspector
/// drew (a plain grouped Form draws large bold ones).
private struct PanelSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        Section {
            content
        } header: {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                // The inspector's tighter gap between sections.
                .padding(.top, -Space.lg) // grid: ok matches the system inspector's section gap
        }
    }
}

/// The sentence, as a link to it in the text (owner's pick "The whole box", 2026-11-22): click
/// anywhere on it. "Show in Text" says so, and a honey edge shows on hover.
private struct SentenceLink: View {
    @Environment(AppModel.self) private var model
    let word: Word
    @State private var hovering = false

    var body: some View {
        Button { model.showSentence(of: word) } label: {
            VStack(alignment: .leading, spacing: Space.xs) {
                SentenceText(sentence: word.sentence, form: word.form)
                    .multilineTextAlignment(.leading)
                HStack(spacing: Space.xs / 2) {
                    Text("Show in Text")
                    Image(systemName: "chevron.right").imageScale(.small)
                }
                .font(.callout.weight(.semibold))
                .foregroundStyle(Palette.accentText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(Space.xs)
        .overlay {
            RoundedRectangle.rounded(Radius.xs)
                .strokeBorder(Palette.accent, lineWidth: 1.5) // grid: ok a stroke, not layout
                .opacity(hovering ? 1 : 0)
        }
        .padding(-Space.xs)
        .onHover { hovering = $0 }
        .animation(Motion.quick, value: hovering)
        .help("Show this sentence in the text")
        .accessibilityLabel("Sentence: \(word.sentence). Show in text")
    }
}
