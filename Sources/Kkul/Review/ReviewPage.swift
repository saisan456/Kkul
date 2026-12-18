import AppKit
import KkulKit
import SwiftUI

/// The Review tab (S-041): today's Kkul words over Anki's deck list (A4), then the study
/// screen with the card, a word-details side card (B2) and keycap answer buttons (C3).
struct ReviewPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let review = model.review
        Group {
            switch review.availability {
            case .ankiNotOpen, .tooOld:
                ReviewUnavailable(availability: review.availability)
            case .checking where review.decks.isEmpty && !review.isStudying:
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            default:
                if let study = review.study {
                    StudyView(study: study)
                } else {
                    DeckListView()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .pageSheet()
        .task { await review.refresh() }
        .onPageShown {
            NSApp.keyWindow?.makeFirstResponder(nil)
            if !review.isStudying { Task { await review.refresh() } }
        }
    }
}

// MARK: - Deck list (A4)

private struct DeckListView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var review = model.review
        VStack(alignment: .leading, spacing: Space.md) {
            KkulWordsHeader()
                .reveal(key: "review", onShow: true)
                .gridProbe("today", area: "review")
            VStack(spacing: 0) {
                DeckHeaderRow()
                Divider().overlay(Surface.hairline)
                List(selection: $review.selectedDeck) {
                    ForEach(Array(review.visibleDecks.enumerated()), id: \.element.id) { index, deck in
                        DeckRowView(deck: deck, hasSubdecks: review.hasSubdecks(deck.name), isExpanded: review.isExpanded(deck.name)) { open, deep in
                            withAnimation(Motion.listChange) { review.setExpanded(open, deck.name, deep: deep) }
                        }
                        .reveal(index: index + 1, key: "review", onShow: true)
                        .tag(deck.name)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                // ← and → close and open the selected folder, as in Finder's list view.
                .onKeyPress(.leftArrow) { toggleSelected(open: false) }
                .onKeyPress(.rightArrow) { toggleSelected(open: true) }
                .contextMenu(forSelectionType: String.self) { names in
                    if let name = names.first {
                        Button("Study \(name.components(separatedBy: "::").last ?? name)") { Task { await review.start(deck: name) } }
                        if review.hasSubdecks(name) {
                            Divider()
                            Button(review.isExpanded(name) ? "Collapse" : "Expand") {
                                withAnimation(Motion.listChange) { review.setExpanded(!review.isExpanded(name), name) }
                            }
                            Button("Expand All Inside") { withAnimation(Motion.listChange) { review.setExpanded(true, name, deep: true) } }
                        }
                    }
                    Divider()
                    Button("Expand All") { withAnimation(Motion.listChange) { review.expandAll() } }
                    Button("Collapse All") { withAnimation(Motion.listChange) { review.collapseAll() } }
                } primaryAction: { names in
                    if let name = names.first { Task { await review.start(deck: name) } }
                }
                .overlay {
                    if review.decks.isEmpty {
                        ContentUnavailableView("No decks in Anki", systemImage: "rectangle.stack",
                                               description: Text("Add words from Mine, or make a deck in Anki."))
                    }
                }
            }
            .clipShape(.rounded(Radius.md))
            .card()
            .gridProbe("decks", area: "review")
            HStack {
                if let problem = review.problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary).lineLimit(1)
                } else {
                    SyncStatusLine(review: review).lineLimit(1)
                }
                Spacer()
                if let selected = review.selectedDeck, selected != review.kkulDeck {
                    Button("Study \(selected.components(separatedBy: "::").last ?? selected)") {
                        Task { await review.start(deck: selected) }
                    }
                    .help("Study the selected deck (double-click a row)")
                }
                SyncButton()
            }
        }
        .padding(Space.margin)
        .gridArea("review")
    }
}

private extension DeckListView {
    func toggleSelected(open: Bool) -> KeyPress.Result {
        let review = model.review
        guard let name = review.selectedDeck else { return .ignored }
        if review.hasSubdecks(name), review.isExpanded(name) != open {
            withAnimation(Motion.listChange) { review.setExpanded(open, name) }
            return .handled
        }
        // ← on a closed folder or a deck: go up to its folder.
        if !open, name.contains("::") {
            review.selectedDeck = name.components(separatedBy: "::").dropLast().joined(separator: "::")
            return .handled
        }
        return .ignored
    }
}

/// A3's big number: Kkul words due today, and the one primary action.
private struct KkulWordsHeader: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let review = model.review
        let counts = review.kkulCounts ?? .init(new: 0, learning: 0, review: 0)
        HStack(alignment: .center, spacing: Space.lg) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(review.kkulSharesParent ? "Words in \(review.kkulDeck) due today" : "Kkul words due today")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text(counts.due, format: .number)
                    .font(.system(size: 40, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                CountsLine(counts: counts)
                if review.kkulSharesParent {
                    Text("Kkul's folder is empty in Settings, so this studies all of \(review.kkulDeck).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: Space.md)
            Button {
                Task { await review.start() }
            } label: { ShortcutLabel("Study Kkul Words", keys: "↩") }
                .buttonStyle(.honeyProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(counts.due == 0 || review.isBusy)
                .help("Study the words you mined, in Anki's order (Return)")
        }
        .padding(Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Surface.hero, in: .rounded(Radius.md))
    }
}

/// "12 new · 3 learning · 41 due" in Anki's colors.
struct CountsLine: View {
    let counts: AnkiReview.DeckCounts

    var body: some View {
        HStack(spacing: Space.md) {
            Text("\(counts.new) new").foregroundStyle(Palette.easy)
            Text("\(counts.learning) learning").foregroundStyle(Palette.again)
            Text("\(counts.review) due").foregroundStyle(Palette.good)
        }
        .font(.callout.weight(.semibold))
        .monospacedDigit()
    }
}

private enum DeckColumns {
    static let count: CGFloat = 44
    /// The disclosure triangle's column, so names line up with and without one.
    static let disclosure: CGFloat = Space.lg
}

private struct DeckHeaderRow: View {
    var body: some View {
        HStack(spacing: Space.xs) {
            Text("All decks").frame(maxWidth: .infinity, alignment: .leading)
            Text("New").frame(width: DeckColumns.count, alignment: .trailing)
            Text("Lrn").frame(width: DeckColumns.count, alignment: .trailing)
            Text("Due").frame(width: DeckColumns.count, alignment: .trailing)
        }
        .font(.caption.weight(.semibold))
        .textCase(.uppercase)
        .foregroundStyle(.secondary)
        .padding(.horizontal, Space.lg)
        .padding(.vertical, Space.sm)
    }
}

private struct DeckRowView: View {
    let deck: ReviewModel.DeckRow
    let hasSubdecks: Bool
    let isExpanded: Bool
    /// Open or close; the second value is Option held (every folder inside too).
    let toggle: (Bool, Bool) -> Void

    var body: some View {
        HStack(spacing: Space.xs) {
            HStack(spacing: Space.xs) {
                if hasSubdecks {
                    Button {
                        toggle(!isExpanded, NSEvent.modifierFlags.contains(.option))
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .frame(width: DeckColumns.disclosure, height: DeckColumns.disclosure)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isExpanded ? "Collapse \(deck.title)" : "Expand \(deck.title)")
                    .help(isExpanded ? "Hide the decks inside (Option-click: every level)" : "Show the decks inside (Option-click: every level)")
                } else {
                    Color.clear.frame(width: DeckColumns.disclosure, height: DeckColumns.disclosure)
                }
                Text(deck.title).lineLimit(1)
            }
            .padding(.leading, CGFloat(deck.depth) * Space.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            count(deck.counts.new, Palette.easy)
            count(deck.counts.learning, Palette.again)
            count(deck.counts.review, Palette.good)
        }
        .padding(.horizontal, Space.xs)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(deck.title): \(deck.counts.new) new, \(deck.counts.learning) learning, \(deck.counts.review) due")
    }

    private func count(_ value: Int, _ color: Color) -> some View {
        Text(value, format: .number)
            .monospacedDigit()
            .foregroundStyle(value == 0 ? AnyShapeStyle(.tertiary) : AnyShapeStyle(color))
            .frame(width: DeckColumns.count, alignment: .trailing)
    }
}

// MARK: - Study (B2 + C3)
// Space, 1–4, R and Esc: ReviewModel.startKeys reads them while this screen shows.

private struct StudyView: View {
    @Environment(AppModel.self) private var model
    let study: ReviewModel.Study

    var body: some View {
        VStack(spacing: Space.md) {
            topLine
                .gridProbe("study-top", area: "study")
            if let problem = model.review.problem {
                StudyProblem(message: problem)
                    .gridProbe("study-problem", area: "study")
            }
            if let card = study.card {
                HStack(alignment: .top, spacing: Space.md) {
                    CardWebView(html: ReviewModel.displayHTML(study.showsAnswer ? card.rendered.answerHtml : card.rendered.questionHtml),
                                css: card.rendered.css)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipShape(.rounded(Radius.lg))
                        .card(radius: Radius.lg)
                    if study.showsAnswer, let details = card.details {
                        WordDetailsCard(details: details)
                            .frame(width: Layout.detailsPanel)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .gridProbe("card", area: "study")
                .animation(Motion.ui, value: study.showsAnswer)
                if study.showsAnswer {
                    AnswerKeys(answers: card.prediction.answers, pressed: model.review.pressed) { rating in Task { await model.review.answer(rating) } }
                        .gridProbe("answers", area: "study")
                } else {
                    Button { model.review.reveal() } label: { ShortcutLabel("Show Answer", keys: "Space") }
                        .buttonStyle(.honeyProminent)
                        .help("Show the answer side (Space)")
                        .frame(minHeight: AnswerKeys.height)
                }
            } else {
                DoneView(study: study)
            }
        }
        .padding(Space.margin)
        .gridArea("study")
        .onAppear { model.review.startKeys { [weak model] in model?.page == .review && NSApp.isActive } }
        .onDisappear { model.review.stopKeys() }
    }

    private var topLine: some View {
        HStack(spacing: Space.md) {
            Button("Decks", systemImage: "chevron.backward") { model.review.stop() }
                .help("Back to the deck list (Esc)")
            Text(study.title).font(.headline)
            if let confirmation = model.review.confirmation {
                AnswerConfirmation(confirmation: confirmation)
                    .id(confirmation.id)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
            Spacer()
            HStack(spacing: Space.sm) {
                Text(study.counts.new, format: .number).foregroundStyle(Palette.easy)
                Text("·").foregroundStyle(.tertiary)
                Text(study.counts.learning, format: .number).foregroundStyle(Palette.again)
                Text("·").foregroundStyle(.tertiary)
                Text(study.counts.review, format: .number).foregroundStyle(Palette.good)
            }
            .font(.headline)
            .monospacedDigit()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(study.counts.new) new, \(study.counts.learning) learning, \(study.counts.review) due")
            if study.showsAnswer, study.card?.sounds.isEmpty == false {
                Button("Replay Audio", systemImage: "speaker.wave.2") { model.review.replay() }
                    .labelStyle(.iconOnly)
                    .help("Play the card's audio again (R)")
            }
        }
        .animation(Motion.appear, value: model.review.confirmation)
    }
}

/// Anki refused an answer, or the next card didn't load: say why, and offer to load it again.
private struct StudyProblem: View {
    @Environment(AppModel.self) private var model
    let message: String

    var body: some View {
        HStack(spacing: Space.md) {
            Label(message, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Reload Card") { Task { await model.review.reloadCard() } }
                .disabled(model.review.isBusy)
                .help("Ask Anki for the current card again")
        }
        .padding(.horizontal, Space.lg)
        .padding(.vertical, Space.md)
        .background(Surface.hero, in: .rounded(Radius.md))
    }
}

/// B2's side card: what Kkul knows about the word, once the answer shows.
private struct WordDetailsCard: View {
    let details: ReviewModel.WordDetails

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            LevelBadge(level: details.level)
            if !details.sentence.isEmpty {
                Text("From your text").font(.caption).foregroundStyle(.secondary)
                SentenceText(sentence: details.sentence, form: details.form)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Mined \(details.minedAt.formatted(.dateTime.month(.abbreviated).day()))")
                .font(.caption).foregroundStyle(.secondary)
            if !details.alternatives.isEmpty {
                Text("Also: \(details.alternatives.joined(separator: " · "))")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// C3: cream keycap buttons with Anki's color on top, the key printed on each, and the
/// interval Anki gives.
struct AnswerKeys: View {
    static let height: CGFloat = 64
    let answers: [AnkiReview.Answer]
    /// The key just pressed (click or 1–4), lit while Anki takes the answer.
    var pressed: AnkiReview.Rating? = nil
    let action: (AnkiReview.Rating) -> Void

    var body: some View {
        HStack(spacing: Space.sm) {
            ForEach(answers, id: \.rating) { answer in
                Button { action(answer.rating) } label: {
                    AnswerKeyLabel(answer: answer)
                }
                .buttonStyle(AnswerKeyStyle(color: answer.rating.color, isLit: pressed == answer.rating))
                .help("\(answer.rating.title): next in \(answer.interval) (\(answer.rating.key))")
            }
        }
        .frame(height: Self.height)
    }
}

private struct AnswerKeyLabel: View {
    let answer: AnkiReview.Answer

    var body: some View {
        VStack(spacing: Space.xs / 2) {
            HStack(spacing: Space.xs) {
                Text("\(answer.rating.key)")
                    .font(.caption.weight(.heavy))
                    .frame(width: Space.xl, height: Space.xl)
                    .background(Surface.canvas, in: .rounded(Radius.xs))
                    .overlay { RoundedRectangle.rounded(Radius.xs).strokeBorder(Surface.hairline, lineWidth: 1) }
                Text(answer.rating.title).font(.body.weight(.semibold))
            }
            Text(answer.interval)
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(answer.rating.title), next in \(answer.interval)")
    }
}

private struct AnswerKeyStyle: ButtonStyle {
    let color: Color
    /// Pressed from the keyboard or just clicked: the key fills with its color and dips.
    var isLit = false
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed || isLit
        configuration.label
            .foregroundStyle(.primary)
            .background(down ? Surface.hero : hovering ? Surface.hover : Surface.card, in: .rounded(Radius.md))
            .background { if isLit { color.opacity(0.18) } }
            .overlay(alignment: .top) {
                color.frame(height: isLit ? Space.sm : Space.xs)
            }
            .clipShape(.rounded(Radius.md))
            .overlay {
                RoundedRectangle.rounded(Radius.md)
                    .strokeBorder(isLit ? AnyShapeStyle(color) : AnyShapeStyle(Surface.hairline), lineWidth: isLit ? 2 : 1)
            }
            .scaleEffect(down ? 0.96 : 1)
            .animation(Motion.quick, value: down)
            .onHover { hovering = $0 }
            .contentShape(.rounded(Radius.md))
    }
}

/// "✓ Good · 4d" for a moment after an answer, so you see which key went to Anki.
private struct AnswerConfirmation: View {
    let confirmation: ReviewModel.Confirmation

    var body: some View {
        let rating = confirmation.rating
        Label {
            Text(confirmation.interval.map { "\(rating.title) · \($0)" } ?? rating.title)
                .monospacedDigit()
        } icon: {
            Image(systemName: "checkmark")
        }
        .font(.callout.weight(.semibold))
        .foregroundStyle(rating.color)
        .padding(.horizontal, Space.sm)
        .padding(.vertical, Space.xs)
        .background(rating.color.opacity(0.14), in: .capsule)
        .accessibilityLabel("Answered \(rating.title)")
    }
}

extension AnkiReview.Rating {
    var color: Color {
        switch self {
        case .again: Palette.again
        case .hard: Palette.hard
        case .good: Palette.good
        case .easy: Palette.easy
        }
    }
}

/// The queue is empty: a happy drop and back to the decks.
private struct DoneView: View {
    @Environment(AppModel.self) private var model
    let study: ReviewModel.Study

    var body: some View {
        MascotEmptyState(mood: .proud, title: "All done for today",
                         message: study.answered == 0 ? "Nothing is due in \(study.title) right now."
                             : "You reviewed \(study.answered) \(study.answered == 1 ? "card" : "cards"). Anki will bring them back when they're due.") {
            Button { model.review.stop() } label: { ShortcutLabel("Back to Decks", keys: "↩") }
                .buttonStyle(.honeyProminent)
                .keyboardShortcut(.defaultAction)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - No Anki

/// Anki closed or AnkiConnect too old: the one-line fix instead of decks.
private struct ReviewUnavailable: View {
    @Environment(AppModel.self) private var model
    let availability: ReviewModel.Availability

    var body: some View {
        let anki = model.anki
        MascotEmptyState(mood: .worried,
                         title: availability == .tooOld ? "Update AnkiConnect to review here" : "Open Anki to review",
                         message: availability == .tooOld
                             ? "Review needs a newer AnkiConnect. In Anki, choose Tools > Add-ons, select AnkiConnect, click Check for Updates, then restart Anki."
                             : "Kkul studies your decks with Anki's own scheduling, so Anki needs to be running. It can run hidden in the background.") {
            if availability == .ankiNotOpen, anki.isAnkiInstalled {
                Button(anki.isOpeningInBackground ? "Opening Anki…" : "Open Anki in Background") {
                    Task { await model.openAnkiInBackground() }
                }
                .buttonStyle(.honeyProminent)
                .disabled(anki.isOpeningInBackground)
                .help("Start Anki hidden, without its window, then show your decks here (⌥⌘A)")
            }
            Button("Retry") { Task { await model.review.refresh() } }
                .help("Check for Anki again (⌘R)")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Sync

/// Sync with AnkiWeb, at the bottom right of the deck list, without switching to Anki.
struct SyncButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let review = model.review
        Button {
            Task { await review.sync() }
        } label: {
            Label {
                Text(review.syncStatus.isBusy ? "Syncing…" : "Sync")
            } icon: {
                Image(systemName: Self.symbol(review.syncStatus))
                    .foregroundStyle(Palette.accentText)
                    .symbolEffect(.rotate, options: .repeat(.continuous), isActive: review.syncStatus == .syncing && !Motion.reduceMotion)
            }
        }
        .buttonStyle(.honey)
        .disabled(review.syncStatus.isBusy)
        .help(review.syncSummary)
    }

    static func symbol(_ status: ReviewModel.SyncStatus) -> String {
        switch status {
        case .failed: "exclamationmark.arrow.triangle.2.circlepath"
        case .waitingInAnki: "hand.raised"
        default: "arrow.triangle.2.circlepath"
        }
    }
}

/// The last sync, in a line under the deck list. Nothing until the first sync this session.
struct SyncStatusLine: View {
    let review: ReviewModel

    var body: some View {
        switch review.syncStatus {
        case .idle:
            EmptyView()
        case .syncing:
            Label("Syncing with AnkiWeb…", systemImage: "arrow.triangle.2.circlepath").foregroundStyle(.secondary)
        case .waitingInAnki:
            HStack(spacing: Space.sm) {
                Label("Anki asks what to keep. Choose in Anki's window.", systemImage: "hand.raised").foregroundStyle(.secondary)
                Button("Show Anki") { AnkiLink.ankiURL.map {
                    NSWorkspace.shared.openApplication(at: $0, configuration: NSWorkspace.OpenConfiguration())
                } }
            }
        case .done:
            Label(review.syncSummary, systemImage: "checkmark.circle").foregroundStyle(.secondary)
        case .failed(let message):
            Label("Couldn't sync: \(message)", systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
        }
    }
}
