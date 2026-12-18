import SwiftData
import SwiftUI

/// The clock button in the toolbar: the latest texts in a popover. Opening
/// one shows it on the Mine page again (S-014).
struct RecentSessionsButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Button("Recent Texts", systemImage: Sessions.symbol) { model.showsRecentSessions.toggle() }
            .buttonStyle(.automatic)
            .help("Reopen a text you mined before (⇧⌘Y)")
            .popover(isPresented: $model.showsRecentSessions, arrowEdge: .bottom) {
                RecentSessionsList()
            }
    }
}

/// The popover's list: the latest texts, and a way to all of them.
private struct RecentSessionsList: View {
    @Environment(AppModel.self) private var model
    @Query(Self.latest) private var sessions: [MiningSession]

    private static var latest: FetchDescriptor<MiningSession> {
        var descriptor = FetchDescriptor<MiningSession>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        descriptor.fetchLimit = 6
        return descriptor
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("Recent Texts")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, Space.sm)
            if sessions.isEmpty {
                MascotEmptyState(mood: .snoozing, title: "Nothing here yet",
                                 message: "Every text you mine is kept here, so you can come back to it.", compact: true) {
                    Button {
                        model.showsRecentSessions = false
                        model.newText()
                    } label: { ShortcutLabel("Paste a Text", keys: "⌘N") }
                        .buttonStyle(.honeyProminent)
                        .help("Start a new text on the Mine page (⌘N)")
                }
                .frame(maxWidth: .infinity)
            }
            ForEach(sessions) { session in
                RecentSessionRow(session: session, isCurrent: session.uid == model.currentSessionID) {
                    model.showsRecentSessions = false
                    model.open(session)
                }
            }
            Divider()
                .padding(.vertical, Space.xs)
            Button {
                model.showsRecentSessions = false
                model.showsAllSessions = true
            } label: {
                Text("Show All Texts…")
                    .foregroundStyle(Palette.accentText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, Space.sm)
            .padding(.bottom, Space.xs)
        }
        .padding(Space.sm)
        .frame(width: Layout.popoverWidth)
    }
}

private struct RecentSessionRow: View {
    let session: MiningSession
    let isCurrent: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            SessionRow(session: session)
                .padding(.horizontal, Space.sm)
                .padding(.vertical, Space.xs)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    RoundedRectangle.rounded(Radius.row)
                        .fill(hovering ? Surface.hover : isCurrent ? Surface.card : .clear)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.hover, value: hovering)
        .help("Open this text on the Mine page")
    }
}

/// Every text, in a sheet (⌘Y). Open, search, or delete them.
struct AllSessionsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            SessionsList()
            Divider()
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.honeyProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(Space.lg)
        }
        .frame(width: Layout.sessionsSheet.width, height: Layout.sessionsSheet.height)
        .warmCanvas()
        .buttonStyle(.honey)
        .noInitialFocus()
    }
}

/// All past pastes with their words (S-014).
private struct SessionsList: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \MiningSession.createdAt, order: .reverse) private var sessions: [MiningSession]
    @State private var selection: UUID?
    @State private var deleting: MiningSession?
    @State private var search = ""

    var body: some View {
        let shown = search.isEmpty ? sessions : sessions.filter { $0.text.localizedCaseInsensitiveContains(search) }
        List(selection: $selection) {
            ForEach(shown) { session in
                SessionRow(session: session)
                    .tag(session.uid)
                    .contextMenu {
                        Button("Open") { open(session) }
                        Divider()
                        Button("Delete Text…", role: .destructive) { deleting = session }
                    }
            }
        }
        .contextMenu(forSelectionType: UUID.self) { _ in } primaryAction: { ids in
            if let id = ids.first, let session = sessions.first(where: { $0.uid == id }) { open(session) }
        }
        .onKeyPress(.return) {
            guard let session = sessions.first(where: { $0.uid == selection }) else { return .ignored }
            open(session)
            return .handled
        }
        .onDeleteCommand { deleting = sessions.first { $0.uid == selection } }
        .overlay {
            if sessions.isEmpty {
                MascotEmptyState(mood: .snoozing, title: "Nothing here yet",
                                 message: "Every text you mine is kept here, so you can come back to it.") {
                    Button {
                        model.showsAllSessions = false
                        model.newText()
                    } label: { ShortcutLabel("Paste a Text", keys: "⌘N") }
                        .buttonStyle(.honeyProminent)
                        .help("Start a new text on the Mine page (⌘N)")
                }
            } else if shown.isEmpty {
                MascotEmptyState(mood: .searching, title: "No texts match “\(search)”",
                                 message: "Try a shorter word, or one from the start of the text.") {
                    Button("Clear Search") { search = "" }
                        .help("Clear the search")
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: Space.sm) {
                Text("All Texts").font(.title2.weight(.semibold))
                HStack(spacing: Space.sm) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search Texts", text: $search, prompt: Text("Search"))
                        .textFieldStyle(.plain)
                }
                .padding(.horizontal, Space.md)
                .frame(minHeight: Layout.buttonHeight)
                .background(Surface.card, in: Capsule())
                .overlay { Capsule().strokeBorder(Surface.hairline, lineWidth: 1) }
            }
            .padding([.horizontal, .top], Space.lg)
            .padding(.bottom, Space.sm)
        }
        .confirmationDialog("Delete This Text?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }
        ), presenting: deleting) { session in
            Button("Delete", role: .destructive) { model.deleteSession(session) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The text and its word list are removed from Kkul. Cards already in Anki stay.")
        }
    }

    private func open(_ session: MiningSession) {
        model.showsAllSessions = false
        model.open(session)
    }
}

struct SessionRow: View {
    let session: MiningSession

    var body: some View {
        let words = session.words
        let added = words.filter { $0.wordStatus == .added }.count
        let new = words.filter { $0.wordStatus == .new || $0.wordStatus == .failed || $0.wordStatus == .notChecked }.count
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(session.title)
                .font(.headline)
                .lineLimit(1)
            HStack(spacing: Space.sm) {
                Text(session.createdAt, format: .dateTime.day().month().hour().minute())
                Text("·")
                Text("\(words.count) words")
                if added > 0 {
                    Text("·")
                    Label("\(added) added", systemImage: "checkmark.circle.fill")
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(.green)
                }
                if new > 0 {
                    Text("·")
                    Text("\(new) new")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, Space.xs)
        .accessibilityElement(children: .combine)
    }
}
