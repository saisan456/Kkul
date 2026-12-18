import KkulKit
import SwiftUI

/// First run (S-020): the two things Kkul needs before mining, each with its one button.
struct GetStarted: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            Text("Get Started")
                .font(.title2.weight(.semibold))
            Step(number: 1, done: model.library.hasTranslations,
                 title: "Add your Korean dictionaries",
                 detail: "Download free ones from Kkul's selection, or import Yomichan dictionaries you have.") {
                HStack(spacing: Space.sm) {
                    Button("Download…") { model.showDownloads() }
                        .help("Download free dictionaries from Kkul's selection (⇧⌘D)")
                    Button("Import…") { model.library.importYomichanFolder() }
                        .help("Import your Yomichan dictionaries: the folder Documents > Yomichan > Yomichan Dictionaries > Korean, or files you choose")
                }
            }
            Step(number: 2, done: model.anki.state.isConnected,
                 title: "Open Anki with AnkiConnect",
                 detail: model.anki.state == .addOnMissing
                    ? "In Anki choose Tools > Add-ons > Get Add-ons and enter \(AnkiConnect.addOnCode), then restart Anki."
                    : "Kkul checks your Korean deck and adds cards through Anki. Keep it open while you mine.") {
                if model.anki.isAnkiInstalled, model.anki.state == .ankiNotOpen {
                    Button("Open Anki") { model.anki.openAnki() }
                } else {
                    Button("Retry") { Task { await model.anki.check() } }
                }
            }
            Step(number: 3, done: false, title: "Paste Korean text below",
                 detail: "Subtitles, lyrics, a screenshot (⌘V), or a subtitle file. Then Find Words (⌘↩).") { EmptyView() }
        }
        .padding(Space.lg)
        .background(Surface.hero, in: .rounded(Radius.lg))
        .padding(Space.margin)
    }
}

private struct Step<Action: View>: View {
    let number: Int
    let done: Bool
    let title: String
    let detail: String
    @ViewBuilder let action: () -> Action

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.md) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(number).circle")
                .font(.title3)
                .foregroundStyle(done ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                .accessibilityLabel(done ? "Done" : "Step \(number)")
            VStack(alignment: .leading, spacing: Space.xs / 2) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary)
            }
            Spacer()
            if !done { action() }
        }
    }
}
