import AppKit
import KkulKit
import SwiftUI

/// The toolbar item that shows whether Kkul can reach Anki. Click for details.
struct AnkiStatusButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.controlActiveState) private var activeState
    @State private var showsDetails = false
    /// The window's color scheme, passed in from outside the toolbar.
    var windowScheme: ColorScheme = .light

    var body: some View {
        Button { showsDetails.toggle() } label: {
            AnkiStatusLabel(state: model.anki.state, dimmed: activeState != .key)
                // In a background window in light mode the toolbar glass turns light cream, so
                // white text would vanish: switch to espresso ink (owner's pick, 2026-11-21).
                // In dark mode the glass stays dark and the system text color already reads.
                .foregroundStyle(onLightGlass ? AnyShapeStyle(Palette.ink) : AnyShapeStyle(.primary))
        }
        .help("Shows whether Kkul can reach Anki. Click for details.")
        .popover(isPresented: $showsDetails, arrowEdge: .bottom) {
            AnkiStatusDetails()
                .padding(Space.lg)
                .frame(width: Layout.popoverWidth)
        }
    }

    private var onLightGlass: Bool { activeState != .key && windowScheme == .light }
}

/// A dot and a word, so the status never rests on color alone.
struct AnkiStatusLabel: View {
    let state: AnkiLink.State
    /// A background window: the dot goes gray, like the traffic lights.
    var dimmed = false

    var body: some View {
        HStack(spacing: Space.xs + 2) {
            ZStack {
                if state == .checking && !dimmed {
                    // While looking for Anki a tiny honey ring spins (owner's pick 4.5 B).
                    CheckingRing()
                        .transition(.opacity)
                } else {
                    Circle()
                        .fill(dimmed ? AnyShapeStyle(.secondary) : AnyShapeStyle(color))
                        .transition(.opacity)
                }
            }
            .frame(width: Layout.dot, height: Layout.dot)
            .animation(Motion.quick, value: state)
            Text(title)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
    }

    var title: String {
        switch state {
        case .checking: "Checking Anki…"
        case .connected: "Connected to Anki"
        case .ankiNotOpen: "Anki Isn't Open"
        case .addOnMissing: "AnkiConnect Isn't Installed"
        }
    }

    private var color: Color {
        switch state {
        case .checking: .secondary
        case .connected: .green
        case .ankiNotOpen: .orange
        case .addOnMissing: .red
        }
    }
}

/// A small honey ring that spins while Kkul looks for Anki. Still under Reduce Motion.
private struct CheckingRing: View {
    @State private var turned = false

    var body: some View {
        Circle()
            .trim(from: 0, to: 0.75)
            .stroke(Palette.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .rotationEffect(.degrees(turned ? 360 : 0))
            // Scoped to the rotation: a repeating withAnimation leaks into the toolbar.
            .animation(Motion.spin, value: turned)
            .onAppear { if Motion.spin != nil { turned = true } }
    }
}

/// What the status means and how to fix it, with Retry. Used in the popover and in Settings.
struct AnkiStatusDetails: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let anki = model.anki
        VStack(alignment: .leading, spacing: Space.md) {
            AnkiStatusLabel(state: anki.state)
                .font(.headline)
            Group {
                switch anki.state {
                case .checking:
                    Text("Looking for Anki at \(anki.address).")
                case .connected(let version):
                    Text("Kkul can check your \(anki.parentDeck) deck and add cards. AnkiConnect version \(version).")
                case .ankiNotOpen:
                    Text("Open Anki to check for words you already have and to add new ones. Keep it open while you use Kkul.")
                case .addOnMissing:
                    Text("In Anki, choose Tools > Add-ons > Get Add-ons, enter \(AnkiConnect.addOnCode), then restart Anki.")
                }
            }
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                switch anki.state {
                case .ankiNotOpen where anki.isAnkiInstalled:
                    Button("Open Anki") { anki.openAnki() }
                        .buttonStyle(.honeyProminent)
                case .addOnMissing:
                    Button("Copy Code") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(AnkiConnect.addOnCode, forType: .string)
                    }
                    .buttonStyle(.honeyProminent)
                default:
                    EmptyView()
                }
                Button("Retry") { Task { await anki.check() } }
                    .disabled(anki.state == .checking)
                if anki.state.isConnected {
                    Button("Sync with AnkiWeb") { Task { await model.review.sync() } }
                        .disabled(model.review.syncStatus.isBusy)
                        .help(model.review.syncSummary)
                }
            }
        }
    }
}

/// Settings > Anki: the address, the decks, and the status.
struct AnkiSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var anki = model.anki
        Section {
            AnkiStatusDetails()
                .padding(.vertical, Space.xs)
        }
        Section("Decks") {
            TextField("Parent deck", text: $anki.parentDeck)
            TextField("Kkul folder", text: $anki.folderDeck)
            Toggle("Sort word cards into level decks", isOn: $anki.splitsByLevel)
            LabeledContent(anki.splitsByLevel ? "Beginner words go into" : "New words go into") {
                Text(anki.deck(for: .beginner)).textSelection(.enabled)
            }
            TextField("Grammar deck", text: $anki.grammarDeckName)
            LabeledContent("Grammar cards go into") {
                Text(anki.grammarDeck).textSelection(.enabled)
            }
            Text("Words already anywhere in \(anki.parentDeck) are left out.")
                .foregroundStyle(.secondary)
                .font(.callout)
        }
        Section("Connection") {
            TextField("AnkiConnect address", text: $anki.address)
                .onSubmit { Task { await anki.check() } }
            Toggle(isOn: $anki.opensInBackgroundAtLaunch) {
                Text("Open Anki in the background when Kkul starts")
                Text("Anki starts hidden, without its window, so Review is ready.")
            }
        }
    }
}
