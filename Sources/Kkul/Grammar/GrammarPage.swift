import KkulKit
import SwiftData
import SwiftUI

/// Grammar: the trail of checkpoints through Korea, with a checkpoint's lesson floating over it:
/// its points next to the selected point's page (S-023, S-024, S-027). The trail stays in view,
/// dimmed, around the lesson, so you never lose your place. Search floats over both.
struct GrammarPage: View {
    @Environment(AppModel.self) private var model
    let source: GrammarSource

    var body: some View {
        let lesson = model.openCheckpoints[source].flatMap { AppModel.trail(source).checkpoint($0) }
        ZStack {
            TrailPage(source: source)
                .accessibilityHidden(lesson != nil)
            if let lesson {
                // A click on the trail around the lesson goes back to it.
                Rectangle().fill(.black.opacity(Self.dim))
                    .contentShape(.rect)
                    .onTapGesture { model.closeCheckpoint() }
                    .help("Back to the trail")
                    .accessibilityHidden(true)
                    .transition(.opacity)
                LessonPage(source: source, checkpoint: lesson)
                    .background(Surface.canvas)
                    .clipShape(.rect(cornerRadius: Radius.lg))
                    .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(Surface.hairline))
                    .elevation(.overlay)
                    .padding(Space.section)
                    .accessibilityAddTraits(.isModal)
                    .transition(.asymmetric(insertion: Motion.revealTransition,
                                            removal: .scale(scale: 0.98).combined(with: .opacity)))
            }
        }
        // Snapshots catch the panel at rest, not still springing in.
        .animation(Snapshot.isRunning ? nil : lesson == nil ? Motion.dismiss : Motion.reveal, value: lesson?.id)
        .overlay(alignment: .top) {
            if !(model.grammarSearches[source] ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
                GrammarSearchResults(source: source)
                    .padding(.top, Space.md)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            FirstVisitTip(id: "grammar", text: "Click a checkpoint to open its lesson. Mark every point Known (⌘3) and Kkul walks on.")
        }
        .pageSheet()
        // The search field lives in PageStack, so it leaves the toolbar with the page.
    }

    /// How far the trail dims behind an open lesson.
    private static let dim = 0.3
}

/// One checkpoint's lesson: its points beside the selected point's page.
private struct LessonPage: View {
    @Environment(AppModel.self) private var model
    @Query private var marks: [GrammarMark]
    let source: GrammarSource
    let checkpoint: TrailCheckpoint

    var body: some View {
        let statuses = Dictionary(marks.map { ($0.pointID, $0.grammarStatus) }, uniquingKeysWith: { a, _ in a })
        let inAnki = Set(marks.filter { $0.ankiNoteID != 0 }.map(\.pointID))
        let points = checkpoint.pointIDs.compactMap(AppModel.catalog(source).point)
        // An HStack, not an HSplitView: a split view keeps the list wide and
        // pushes the detail past the window's edge when the window shrinks.
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                LessonHeader(checkpoint: checkpoint, known: points.filter { statuses[$0.markID] == .known }.count, total: points.count)
                Divider()
                GrammarList(source: source, points: points, statuses: statuses)
            }
                .frame(minWidth: Layout.listColumn.min, idealWidth: Layout.listColumn.ideal, maxWidth: Layout.listColumn.max)
            Divider()
            GrammarDetailPane(source: source, statuses: statuses, inAnki: inAnki)
                .frame(minWidth: Layout.detailMin, maxWidth: .infinity, maxHeight: .infinity)
        }
        .onExitCommand { model.closeCheckpoint() }
    }
}

/// Back to the trail, and which lesson this is.
private struct LessonHeader: View {
    @Environment(AppModel.self) private var model
    let checkpoint: TrailCheckpoint
    let known: Int
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            Button { model.closeCheckpoint() } label: {
                Label("Trail", systemImage: "chevron.left")
            }
            .help("Back to the trail (⌘[ or Esc)")
            VStack(alignment: .leading, spacing: Space.xs) {
                Text("\(checkpoint.region.name) · \(checkpoint.subtitle)").font(.subheadline).foregroundStyle(.secondary)
                Text(checkpoint.title).font(.title3.weight(.semibold))
            }
            KnownCounter(known: known, total: total)
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, Space.sm)
    }
}

/// The selected point's page. Its own view, so moving the selection redraws
/// this pane and two rows, not the whole page and list.
private struct GrammarDetailPane: View {
    @Environment(AppModel.self) private var model
    let source: GrammarSource
    let statuses: [String: GrammarStatus]
    let inAnki: Set<String>

    var body: some View {
        if let point = model.selectedGrammarPoint(source) {
            GrammarDetail(catalog: AppModel.catalog(source), point: point, status: statuses[point.markID] ?? .new,
                          inAnki: inAnki.contains(point.markID))
        } else {
            MascotEmptyState(mood: .awake, title: "Pick a grammar point",
                             message: "Its page shows up here: how to attach it, examples and notes.") {
                KeyHint(text: "↑ ↓ to move")
            }
        }
    }
}

/// How much of the grammar list is known (and, with a private course, which list shows):
/// a small card in the corner of the trail's first scene.
struct GrammarSourceSwitch: View {
    @Environment(AppModel.self) private var model
    let source: GrammarSource
    let known: Int
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            #if PRIVATE_COURSE
            // With the private course turned off (Settings > Grammar), only the official list shows.
            if model.showsCourse {
                HoneySegmented("Grammar List", selection: Binding(get: { source }, set: { model.page = Page($0) }),
                               options: [.init(GrammarSource.course, CourseNames.shortName, symbol: Page.grammar.symbol),
                                         .init(GrammarSource.nikl, "Official", symbol: Page.grammarOfficial.symbol)])
                .help("\(CourseNames.name) (⇧⌘G), or NIKL's official grammar list (⌥⇧⌘G)")
            }
            #endif
            KnownCounter(known: known, total: total)
        }
        .padding(Space.md)
        .frame(width: Layout.trailSwitch)
        .card(elevation: .floating)
    }
}

/// The lesson's points with their keyboard focus. Focus lives here, outside the list, so gaining
/// or losing it (every tab switch) only restyles the selection instead of rebuilding every row.
private struct GrammarList: View {
    @Environment(AppModel.self) private var model
    @FocusState private var listFocused: Bool
    let source: GrammarSource
    let points: [GrammarPoint]
    let statuses: [String: GrammarStatus]

    var body: some View {
        let selection = Binding<String?>(get: { model.grammarSelections[source] }, set: { model.grammarSelections[source] = $0 })
        List(selection: selection) {
            ForEach(points) { point in
                HoneySelectableRow { model.grammarSelections[source] == point.id } content: {
                    GrammarRow(point: point, status: statuses[point.markID] ?? .new)
                }
                    .tag(point.id)
                    .id(point.id)
                    .contextMenu { markMenu([point]) }
            }
        }
        .honeySelectionEmphasized(listFocused)
        .focused($listFocused)
        .onAppear { listFocused = true }
        // Back on this tab: ↑ ↓ move through the list at once.
        .onPageShown { listFocused = true }
    }

    @ViewBuilder private func markMenu(_ points: [GrammarPoint]) -> some View {
        ForEach(GrammarStatus.allCases) { status in
            Button("Mark as \(status.title)", systemImage: status.symbol) { model.setGrammarStatus(status, for: points) }
        }
        Divider()
        Button("Add to Anki", systemImage: "plus.rectangle.on.rectangle") { model.addGrammarToAnki(points) }
            .disabled(model.grammarAddBlocker(points) != nil)
    }
}

/// Search over the whole course, floating above the trail: picking a match walks to its
/// checkpoint and opens its card.
private struct GrammarSearchResults: View {
    @Environment(AppModel.self) private var model
    @Query private var marks: [GrammarMark]
    let source: GrammarSource

    var body: some View {
        let catalog = AppModel.catalog(source)
        let trail = AppModel.trail(source)
        let search = model.grammarSearches[source] ?? ""
        let matches = Array(catalog.search(search).prefix(Self.limit))
        let statuses = Dictionary(marks.map { ($0.pointID, $0.grammarStatus) }, uniquingKeysWith: { a, _ in a })
        Group {
            if matches.isEmpty {
                MascotEmptyState(mood: .searching, title: "No grammar matches “\(search)”",
                                 message: "Try the Korean ending, like 습니다, or search in English.") {
                    Button { model.grammarSearches[source] = "" } label: { ShortcutLabel("Clear Search", keys: "Esc") }
                        .help("Clear the search (Esc in the search field)")
                }
                .padding(Space.lg)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(matches) { point in
                            let checkpoint = trail.checkpoint(containing: point.id)
                            Button {
                                model.grammarSelections[source] = point.id
                                if let checkpoint { model.revealCheckpoint(checkpoint.id, source: source) }
                            } label: {
                                HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
                                    GrammarMarkIcon(status: statuses[point.markID] ?? .new)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(point.official.map { "\($0.form)  ·  \(point.title)" } ?? point.title).lineLimit(1)
                                        Text(checkpoint.map { "\($0.region.name) · \($0.subtitle) · \($0.title)" } ?? point.pattern)
                                            .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, Space.md)
                                .padding(.vertical, Space.sm)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .help("Walk to this point's checkpoint")
                        }
                    }
                    .padding(.vertical, Space.xs)
                }
                .frame(maxHeight: Self.maxHeight)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(width: Self.width)
        .card(elevation: .floating)
    }

    private static let limit = 60
    private static let width: CGFloat = 440
    private static let maxHeight: CGFloat = 360
}

private struct GrammarRow: View {
    let point: GrammarPoint
    let status: GrammarStatus

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
            GrammarMarkIcon(status: status)
                .help(status.title)
            VStack(alignment: .leading, spacing: 2) {
                // Official rows: the form, then the English name without its repeated Korean.
                Text(point.official.map { "\($0.form)  ·  \(point.title.components(separatedBy: ": ").first ?? point.title)" } ?? point.title)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(point.official == nil ? point.pattern : point.meaning)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(point.title), \(point.pattern), \(status.title)")
    }
}

/// One grammar point's page.
private struct GrammarDetail: View {
    @Environment(AppModel.self) private var model
    let catalog: GrammarCatalog
    let point: GrammarPoint
    let status: GrammarStatus
    let inAnki: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xxl) {
                header
                if !point.forms.isEmpty {
                    DetailSection(title: "How to Attach") { Bullets(items: point.forms) }
                }
                DetailSection(title: "Examples") {
                    VStack(alignment: .leading, spacing: Space.md) {
                        ForEach(point.examples, id: \.self) { ExampleRow(example: $0) }
                    }
                }
                if !point.notes.isEmpty {
                    DetailSection(title: "Notes") { Bullets(items: point.notes) }
                }
                if !related.isEmpty {
                    DetailSection(title: "Related") {
                        VStack(alignment: .leading, spacing: Space.xs) {
                            ForEach(related) { other in
                                Button { model.showGrammar(other.id) } label: {
                                    HStack(spacing: Space.sm) {
                                        Text(other.official.map { "\($0.form) · \(other.title)" } ?? other.title)
                                            .foregroundStyle(Palette.accentText)
                                        Text(catalog.shortLessonName(other.lesson)).foregroundStyle(.secondary)
                                    }
                                }
                                .buttonStyle(.plain)
                                .help("Open \(other.title)")
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: Layout.readingWidth, alignment: .leading)
            .padding(Space.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
            .gridArea("grammar-detail")
        }
        .id(point.id)
        .confirmationDialog("Remove this grammar card from Anki?", isPresented: Bindable(model).confirmsRemovingGrammar) {
            Button("Remove from Anki", role: .destructive) { model.removeGrammarFromAnki(point) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes the card and any reviews you did on it. You can add it again later.")
        }
    }

    private var related: [GrammarPoint] { point.related.compactMap(catalog.point) }

    private var header: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            Text(lessonLine)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .gridProbe("video", area: "grammar-detail")
            Text(point.title)
                .font(.largeTitle.weight(.semibold))
            Text(point.pattern)
                .font(.title2.weight(.medium))
                .foregroundStyle(Palette.accentText)
                .textSelection(.enabled)
                .padding(.top, Space.xs)
            if let official = point.official {
                OfficialLine(official: official, sameAs: point.sameAs)
            }
            Text(point.meaning)
                .font(.title3)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            if let japanese = point.japanese {
                Text(japanese)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .help("The closest Japanese grammar")
            }
            // Side by side, or stacked when the detail column is narrow.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.md) { statusAndAnki }
                VStack(alignment: .leading, spacing: Space.sm) { statusAndAnki }
            }
            .padding(.top, Space.sm)
            if let summary = model.grammarSummary {
                Text(summary).font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var statusAndAnki: some View {
        HoneySegmented("Status", selection: Binding(get: { status }, set: { model.setGrammarStatus($0, for: [point]) }),
                       options: GrammarStatus.allCases.map { .init($0, $0.title) })
        .fixedSize()
        .help("How well you know this grammar (⌘1 New, ⌘2 Learning, ⌘3 Known)")
        if model.canRemoveFromAnki(point) {
            Button("Remove from Anki", systemImage: "arrow.uturn.backward") { model.confirmsRemovingGrammar = true }
                .disabled(model.isAddingGrammar || !model.anki.state.isConnected)
                .help(model.anki.state.isConnected ? "Delete this grammar card from \(model.anki.grammarDeck) (⌥⌘⌫)"
                      : "Open Anki to remove the card.")
                .fixedSize()
        } else {
            Button("Add to Anki", systemImage: "plus.rectangle.on.rectangle") { model.addGrammarToAnki([point]) }
                .disabled(model.grammarAddBlocker([point]) != nil)
                .help(model.grammarAddBlocker([point]) ?? "Add a grammar card to \(model.anki.grammarDeck) (⌥⌘↩)")
                .fixedSize()
        }
        if model.isAddingGrammar { ProgressView().controlSize(.small) }
    }

    /// "Level 1 · Beginner 1 · Expressions · NIKL #42", or a course's lesson name.
    private var lessonLine: String {
        guard let o = point.official else { return catalog.lessonName(point.lesson) }
        let category = OfficialGrammar.categories.first { $0.korean == o.category }?.english ?? o.category
        return "Level \(o.level) · \(OfficialGrammar.levelName(o.level)) · \(category) · NIKL #\(o.number)"
    }
}

/// NIKL's headword, its related forms, and (with a private course) where that course teaches it.
private struct OfficialLine: View {
    @Environment(AppModel.self) private var model
    let official: GrammarPoint.Official
    let sameAs: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
                Text("Official form").foregroundStyle(.secondary)
                Text(official.form).fontWeight(.medium)
                Text(official.category).foregroundStyle(.secondary)
                if !official.sense.isEmpty { Text("(\(official.sense))").foregroundStyle(.secondary) }
            }
            .textSelection(.enabled)
            if !official.variants.isEmpty {
                Text("Also: \(official.variants)")
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            #if PRIVATE_COURSE
            if let sameAs, let twin = AppModel.grammarPoint(sameAs) {
                Button { model.showGrammar(sameAs) } label: {
                    Label("\(CourseNames.shortName) teaches this in Video \(twin.lesson)", systemImage: Page.grammar.symbol)
                        .foregroundStyle(Palette.accentText)
                }
                .buttonStyle(.plain)
                .help("Open \(twin.title) in the \(CourseNames.pageTitle)")
            }
            #endif
        }
        .font(.callout)
    }
}

private struct DetailSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            Text(title).font(.headline)
            content
        }
    }
}

private struct Bullets: View {
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            ForEach(items, id: \.self) { item in
                HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
                    Text("•").foregroundStyle(.secondary)
                    Text(item)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private struct ExampleRow: View {
    @Environment(AppModel.self) private var model
    let example: GrammarPoint.Example

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
            Button("Play", systemImage: "speaker.wave.2") { Speaker.speak(example.ko, voice: model.voice) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help("Hear this sentence")
            VStack(alignment: .leading, spacing: 2) {
                Text(example.ko).font(.title3).textSelection(.enabled)
                Text(example.en).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
    }
}
