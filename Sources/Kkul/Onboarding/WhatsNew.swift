import KkulKit
import SwiftUI

/// What's New: after an update, the drop shows what changed, once (Help > What's New in Kkul
/// shows it again). Bump `edition` with each set of changes worth telling.
enum WhatsNew {
    static let edition = 3

    static let items: [(symbol: String, title: String, detail: String)] = [
        ("arrow.down.circle", "Download dictionaries", "Get free Korean dictionaries inside Kkul: English and Japanese meanings, word levels, pronunciation and how common each word is. File › Download Dictionaries… (⇧⌘D), or Settings › Dictionaries. Your own imports work as before."),
    ]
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
