import KkulKit
import SwiftUI

/// What's New: after an update, the drop shows what changed, once (Help > What's New in Kkul
/// shows it again). Bump `edition` with each set of changes worth telling.
enum WhatsNew {
    static let edition = 2

    static let items: [(symbol: String, title: String, detail: String)] = {
        var items: [(symbol: String, title: String, detail: String)] = [
            ("text.magnifyingglass", "Hover lookup", "Hold Shift over Korean in any app and the honey drop shows the word. Turn it on in Words › Turn On Hover Lookup (⌥⌘L)."),
            ("sparkles.rectangle.stack", "Kiwi, a smarter reader", "Reads the whole sentence, so irregular verbs and missing spaces come out right. Pick it in Settings › Dictionaries."),
            ("chart.bar", "Stats (⇧⌘S)", "Your year as a honeycomb, your streaks, how much everyday Korean you've added, and milestones."),
            ("sparkles", "Kkul Tour", "A short welcome tour with the honey drop. Replay it any time from Help › Kkul Tour."),
            ("rectangle.stack", "Choose where cards go", "Any deck, an optional Kkul folder, and level decks on or off, in Settings › Anki."),
            ("character.bubble.ja", "Japanese on cards", "Turn the Japanese meaning on or off in Settings › Cards."),
        ]
        #if PRIVATE_COURSE
        items.insert(("text.book.closed", "Pick your grammar courses", "Show only the official list, or \(CourseNames.shortName)'s course too, in Settings › Grammar."), at: items.count - 1)
        #endif
        return items
    }()
}

struct WhatsNewSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var cheer = 0

    var body: some View {
        VStack(spacing: Space.lg) {
            HoneyDrop(mood: .happy, reaction: .bounce, trigger: cheer, breathes: true)
                .frame(width: Layout.tourDrop * 1.25, height: Layout.tourDrop * 1.25)
            Text("What's new in Kkul").font(.title2.weight(.bold))
            VStack(alignment: .leading, spacing: Space.md) {
                ForEach(WhatsNew.items, id: \.title) { item in
                    HStack(alignment: .top, spacing: Space.md) {
                        Image(systemName: item.symbol)
                            .font(.title3)
                            .foregroundStyle(Palette.accentText)
                            .frame(width: Space.xxl)
                        VStack(alignment: .leading, spacing: Space.xs / 2) {
                            Text(item.title).font(.headline)
                            Text(item.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            HStack(spacing: Space.md) {
                Button("Take the Tour") {
                    close()
                    model.startTour()
                }
                .buttonStyle(.pressableQuiet)
                Button("Sweet!") { close() }
                    .buttonStyle(.pressable)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Space.xxl)
        .frame(width: Layout.settingsWidth)
        .warmCanvas()
        .noInitialFocus()
        .task {
            guard !Snapshot.isRunning, !Motion.reduceMotion else { return }
            try? await Task.sleep(for: .seconds(0.3))
            cheer += 1
        }
    }

    private func close() {
        model.whatsNewSeen = WhatsNew.edition
        dismiss()
    }
}

/// A one-time tip from the drop the first time a page opens (Grammar, Stats).
struct FirstVisitTip: View {
    @Environment(AppModel.self) private var model
    let id: String
    let text: String

    var body: some View {
        if model.showsTips, !model.seenTips.contains(id) {
            HStack(alignment: .top, spacing: Space.md) {
                HoneyDrop(mood: .happy, breathes: true)
                    .frame(width: Space.section + Space.sm, height: Space.section + Space.sm)
                Text(text)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Got It") {
                    withAnimation(Motion.dismiss) { _ = model.seenTips.insert(id) }
                }
                .buttonStyle(.honeyProminent)
            }
            .padding(Space.md)
            .frame(maxWidth: Layout.popoverWidth + Space.section * 2)
            .background(Surface.hero, in: .rounded(Radius.md))
            .elevation(.floating)
            .padding(Space.xl)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

extension AppModel {
    /// Tips show for real use, after the tour; snapshots show them only when asked.
    var showsTips: Bool {
        previewsTips || (!Store.isOverridden && !showsTour && whatsNewSeen >= WhatsNew.edition && !showsWhatsNew)
    }
}
