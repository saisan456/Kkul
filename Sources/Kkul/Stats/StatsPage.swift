import AppKit
import KkulKit
import SwiftData
import SwiftUI

/// The Stats tab (S-028): headline numbers, the daily grids, vocabulary, grammar and
/// milestones, all from the study log. One cream sheet that scrolls.
struct StatsPage: View {
    @Environment(AppModel.self) private var model
    @State private var store = StatsStore()
    /// Something was saved while the page was hidden: reload when it shows.
    @State private var isStale = false
    /// The content's width, to pick four cards in a row or 2 × 2.
    @State private var width: CGFloat = 0

    private var isWide: Bool { width >= Layout.statsWide }

    var body: some View {
        Group {
            if let stats = store.stats {
                if stats.isEmpty || model.statsPreviewsEmpty {
                    MascotEmptyState(mood: .sleepy, title: "Your stats start with your first text",
                                     message: "Mine a text, add words to Anki or mark grammar, and every day shows up here.") {
                        Button {
                            model.page = .mine
                            model.newText()
                        } label: { ShortcutLabel("Paste a Text", keys: "⌘N") }
                            .buttonStyle(.honeyProminent)
                            .help("Start a new text on the Mine page (⌘N)")
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    content(stats)
                }
            } else {
                Color.clear
            }
        }
        .overlay(alignment: .bottomTrailing) {
            FirstVisitTip(id: "stats", text: "Swipe the honeycomb with two fingers, or use ← →, to see Mined, Added to Anki and Grammar.")
        }
        .pageSheet()
        .task { await store.reload(model.container) }
        // Hidden behind another tab, only note the change: reading the whole study log on every
        // tick in Mine would slow the app down.
        .onSave { showing in
            if showing { Task { await store.reload(model.container) } } else { isStale = true }
        }
        .onPageShown {
            // Nothing here takes typing: let go of the keys, so they don't reach the hidden
            // Mine or Grammar list (calm: no focus ring on the grid).
            NSApp.keyWindow?.makeFirstResponder(nil)
            guard isStale else { return }
            isStale = false
            Task { await store.reload(model.container) }
        }
    }

    private func content(_ stats: StudyStats) -> some View {
        @Bindable var model = model
        return ScrollViewReader { reader in ScrollView {
            VStack(alignment: .leading, spacing: Space.md) {
                StatTiles(stats: stats, grammarKnown: store.grammarKnown, columns: isWide ? 4 : 2)
                    .gridProbe("tiles", area: "stats")
                ActivityGridCard(stats: stats, category: $model.statsCategory)
                    .reveal(index: 4, key: "stats", onShow: true)
                    .gridProbe("daily-grid", area: "stats")
                let vocabulary = VocabularyCard(stats: stats, topWord: store.topWord)
                let grammar = GrammarProgressCard(levels: store.grammar, next: store.nextPoint) { model.showGrammar($0.id) }
                if isWide {
                    HStack(alignment: .top, spacing: Space.md) {
                        vocabulary.reveal(index: 5, key: "stats", onShow: true)
                        grammar.reveal(index: 6, key: "stats", onShow: true)
                    }
                } else {
                    vocabulary.reveal(index: 5, key: "stats", onShow: true)
                    grammar.reveal(index: 6, key: "stats", onShow: true)
                }
                MilestonesCard(milestones: stats.milestones(grammar: store.grammar), nextWords: stats.nextWordMilestone,
                               wordsAdded: stats.wordsAdded)
                    .reveal(index: 7, key: "stats", onShow: true)
                    .id("milestones")
            }
            .padding(Space.margin)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 - 2 * Space.margin }
            .gridArea("stats")
        }
        .onChange(of: model.statsReveal, initial: true) { _, target in
            if let target { reader.scrollTo(target, anchor: .bottom) }
        }
        }
    }
}

/// A card on the Stats page: a title, an optional note on the right, and its content.
struct StatsCard<Content: View, Accessory: View>: View {
    let title: String
    @ViewBuilder var accessory: Accessory
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer(minLength: Space.sm)
                accessory
            }
            content
        }
        .padding(Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

extension StatsCard where Accessory == EmptyView {
    init(title: String, @ViewBuilder content: () -> Content) {
        self.init(title: title, accessory: { EmptyView() }, content: content)
    }
}

/// What the Stats page shows, worked out off the main thread from the study log.
/// Reloads whenever the store saves; a newer reload wins over a slower older one.
@Observable
final class StatsStore {
    private(set) var stats: StudyStats?
    private(set) var grammar: [GrammarLevelProgress] = []
    private(set) var nextPoint: GrammarPoint?
    /// The word met most in this month's texts, and how often.
    private(set) var topWord: (korean: String, count: Int)?
    private var generation = 0

    /// Official points known, out of 336.
    var grammarKnown: Int { grammar.reduce(0) { $0 + $1.known } }

    func reload(_ container: ModelContainer) async {
        generation += 1
        let mine = generation
        let context = container.mainContext
        let records = ((try? context.fetch(FetchDescriptor<StudyEvent>())) ?? []).compactMap(\.record)
        let marks = (try? context.fetch(FetchDescriptor<GrammarMark>())) ?? []
        var statuses: [String: String] = [:]
        for mark in marks where mark.grammarStatus != .new { statuses[mark.pointID] = mark.status }
        let monthStart = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
        let sessions = (try? context.fetch(FetchDescriptor<MiningSession>(predicate: #Predicate { $0.createdAt >= monthStart }))) ?? []
        var met: [String: Int] = [:]
        for session in sessions {
            for word in session.words { met[word.korean, default: 0] += word.count }
        }
        let result = await Self.compute(records: records, statuses: statuses)
        guard mine == generation else { return }
        stats = result.stats
        grammar = result.grammar
        nextPoint = result.next
        topWord = met.max { $0.value < $1.value || ($0.value == $1.value && $0.key > $1.key) }.map { ($0.key, $0.value) }
    }

    nonisolated struct Computed: Sendable {
        let stats: StudyStats
        let grammar: [GrammarLevelProgress]
        let next: GrammarPoint?
    }

    @concurrent
    nonisolated private static func compute(records: [StudyRecord], statuses: [String: String]) async -> Computed {
        Computed(stats: StudyStats(records: records),
                 grammar: StudyStats.grammarProgress(statuses: statuses),
                 next: StudyStats.nextGrammarPoint(statuses: statuses))
    }
}
