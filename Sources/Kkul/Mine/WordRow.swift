import KkulKit
import SwiftUI

struct WordRow: View {
    @Environment(AppModel.self) private var model
    @Bindable var word: Word

    var body: some View {
        HStack(alignment: .center, spacing: Space.md) {
            StatusMark(word: word)
                .frame(width: Space.lg)
            Button("Play", systemImage: "speaker.wave.2") { Speaker.speak(word.korean, voice: model.voice) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help("Play \(word.korean) with the card's voice")
            VStack(alignment: .leading, spacing: Space.xs / 2) {
                Text(word.korean)
                    .font(.title3.weight(.medium))
                if word.form != word.korean {
                    Text(word.form)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            // One width on every row, so the translations line up.
            .frame(width: 120, alignment: .leading)
            // No sentence column (S-040): the text sits beside the list, or a click away.
            ShortTranslationCell(word: word)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Gives way first on a narrow page, so the chip and the picture stay whole.
                .layoutPriority(-1)
            StatusChip(state: model.state(of: word))
            PictureThumbnail(word: word)
        }
        .padding(.vertical, Space.xs / 2)
        .opacity(word.isTicked || word.wordStatus == .added ? 1 : 0.55)
        .contextMenu {
            let mark = model.words.mark(of: word.korean)
            Button(mark == .known ? "Unmark Known" : "Mark as Known") { model.toggleKnown(word) }
            if word.wordStatus != .added {
                Button(mark == .ignored ? "Stop Ignoring" : "Ignore") { model.toggleIgnored(word) }
                Divider()
                Button(word.isTicked ? "Untick" : "Tick") { model.setTicked(!word.isTicked, word) }
                Button("Edit Short Translation") { model.editingWordID = word.uid }
                Picker("Level", selection: Binding(get: { word.wordLevel }, set: { model.setLevel($0, word) })) {
                    ForEach(WordLevel.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                if !word.pictureURL.isEmpty { Button("Remove Picture") { model.removePicture(word) } }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(word.korean), \(word.shortTranslation), \(word.wordLevel.title), \(model.state(of: word).title), \(accessibilityState)")
    }

    private var accessibilityState: String {
        switch word.wordStatus {
        case .added: "added"
        case .failed: "couldn't be added: \(word.errorMessage)"
        default: word.isTicked ? "ticked" : "not ticked, skipped"
        }
    }
}

/// The tick, or a check mark once added, or a warning when Anki refused the word.
private struct StatusMark: View {
    @Environment(AppModel.self) private var model
    @Environment(\.onHoneySelection) private var onHoney
    let word: Word

    var body: some View {
        switch word.wordStatus {
        case .added:
            AddedCheck(wave: model.justAdded[word.uid])
                .foregroundStyle(onHoney ? Palette.onAccent : .green)
                .help("Added to Anki")
        case .failed where word.isTicked:
            Image(systemName: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
                .help("Couldn't be added: \(word.errorMessage). Add to Anki tries again.")
        default:
            Toggle("Add", isOn: Binding(get: { word.isTicked }, set: { model.setTicked($0, word) }))
                .toggleStyle(.honeyCheckbox)
                .labelsHidden()
                .disabled(model.isAdding)
                .help(word.isTicked ? "Untick to leave this word out (Space)" : "Tick to add this word to Anki (Space)")
                // Where the tick sits, so a honey drop can fly from it to the Add button.
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { DripFrames.shared.ticks[word.uid] = $0 }
                .onDisappear { DripFrames.shared.ticks[word.uid] = nil }
        }
    }
}

/// The green check after Add to Anki. Just added: it pops in, one row after
/// another (the wave). Otherwise it's simply there.
private struct AddedCheck: View {
    /// This word's place in the wave, or nil when it wasn't just added.
    let wave: Int?
    @State private var landed = false

    var body: some View {
        Image(systemName: "checkmark.circle.fill")
            .scaleEffect(landed || wave == nil ? 1 : 0.01)
            .onAppear {
                guard let wave, !landed else { return }
                // The drops fall first, then the checks land.
                let delay = Motion.Beat.drip * 0.5 + Double(min(wave, 12)) * Motion.Beat.stagger
                withAnimation(Motion.celebrate.delay(delay)) { landed = true }
            }
    }
}

/// The short translation, edited in place: double-click or Return, then Return saves and Escape cancels.
private struct ShortTranslationCell: View {
    @Environment(AppModel.self) private var model
    @Bindable var word: Word
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        if model.editingWordID == word.uid {
            TextField("Short translation", text: $draft)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onAppear {
                    draft = word.shortTranslation
                    focused = true
                }
                .onSubmit { save() }
                .onExitCommand { model.editingWordID = nil }
                .onChange(of: focused) { _, isFocused in if !isFocused, model.editingWordID == word.uid { save() } }
                .help(draft.trimmingCharacters(in: .whitespaces).isEmpty ? "The reverse card needs a short translation." : "Return saves, Escape cancels")
        } else {
            Text(word.shortTranslation)
                .lineLimit(1)
                .help(word.senses.joined(separator: "\n"))
                // Simultaneous, so a single click selects the row at once instead of
                // waiting out the double-click interval first.
                .simultaneousGesture(TapGesture(count: 2).onEnded {
                    if word.wordStatus != .added { model.editingWordID = word.uid }
                })
        }
    }

    private func save() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { word.shortTranslation = text }
        model.editingWordID = nil
        try? model.container.mainContext.save()
    }
}

/// The card's picture, small, with a remove button on hover.
private struct PictureThumbnail: View {
    @Environment(AppModel.self) private var model
    let word: Word
    @State private var hovering = false
    static let size = Space.xxl + Space.xs

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if !word.pictureURL.isEmpty {
                WordPicture(word: word, maxSide: Self.size, fill: true) {
                    Color.secondary.opacity(0.15)
                } missing: {
                    Image(systemName: "photo.badge.exclamationmark")
                        .foregroundStyle(.tertiary)
                        .help("The picture couldn't be loaded")
                }
                .frame(width: Self.size, height: Self.size)
                .clipShape(.rounded(Radius.xs))
                .help("The card's picture, from Pixabay")
                if hovering, word.wordStatus != .added {
                    Button("Remove Picture", systemImage: "xmark.circle.fill") { model.removePicture(word) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.white, .black.opacity(0.6))
                        .offset(x: Space.xs, y: -Space.xs) // grid: ok, a badge on the thumbnail's corner
                        .help("Remove the picture from this card")
                }
            } else {
                Color.clear
            }
        }
        .frame(width: Self.size, height: Self.size)
        .onHover { hovering = $0 }
    }
}

/// The level badge as a menu: choose another level and the word moves to that deck (S-012).
struct LevelMenu: View {
    @Environment(AppModel.self) private var model
    let word: Word

    var body: some View {
        Menu {
            ForEach(WordLevel.allCases, id: \.self) { level in
                Button {
                    model.setLevel(level, word)
                } label: {
                    if level == word.wordLevel { Label(level.title, systemImage: "checkmark") } else { Text(level.title) }
                }
            }
        } label: {
            LevelBadge(level: word.wordLevel)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .fixedSize()
        .help("Change the level; the card goes into that level's deck")
        .accessibilityLabel("Level, \(word.wordLevel.title)")
    }
}
