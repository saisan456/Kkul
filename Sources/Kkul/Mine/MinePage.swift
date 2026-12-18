import AppKit
import KkulKit
import SwiftUI

/// Paste text, find words, add them to Anki (S-003 to S-008).
struct MinePage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var width: CGFloat = 0

    var body: some View {
        // The details panel is a column of Kkul's own, like Grammar's detail, not
        // the system inspector: on macOS 26 that floats as Liquid Glass, whose rim
        // drew a light line down the espresso frame (glass is for floating
        // controls, not content).
        // Three columns when there's room (S-040): the text, the words, the details. Narrower,
        // the text folds back to one line above the words.
        let wide = width - (model.showsInspector ? Layout.detailsPanel : 0) >= Layout.textColumn + Layout.wordsColumnMin
        let session = model.currentSession
        let textColumn = wide && session?.reading != nil
        HStack(spacing: 0) {
            if textColumn, let session {
                ReadingColumn(session: session)
                    .frame(width: Layout.textColumn)
                    .frame(maxHeight: .infinity)
                    .pageSheet([.leading, .bottom])
                if !Surface.showsFrame(contrast) { Divider() }
            }
            Group {
                if let session {
                    WordList(session: session)
                } else {
                    TextEditorPane()
                }
            }
            .pageSheet(model.showsInspector ? [.leading, .bottom] : [.horizontal, .bottom])
            if model.showsInspector {
                if !Surface.showsFrame(contrast) { Divider() }
                WordInspector()
                    // Fill the column even when the content is short (Pick a
                    // word), so the sheet reaches every edge.
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .pageSheet([.horizontal, .bottom])
                    .frame(width: Layout.detailsPanel)
                    .transition(.move(edge: .trailing))
            }
        }
        .animation(model.showsInspector ? Motion.appear : Motion.dismiss, value: model.showsInspector)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: textColumn, initial: true) { _, shows in
            model.showsTextColumn = shows
            if shows { model.showsWholeText = false }
        }
        // Its toolbar buttons live in ContentView, so they leave with the page.
    }
}

/// The editor where text is pasted.
private struct TextEditorPane: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @FocusState private var focused: Bool

    @State private var pasteMonitor: Any?
    @State private var isDropTarget = false

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            if model.needsSetup {
                GetStarted()
                Divider()
            }
            if let picture = model.sourcePicture {
                HStack(spacing: Space.md) {
                    Image(nsImage: picture)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 120, maxHeight: 64)
                        .clipShape(.rounded(Radius.xs))
                    if model.isReadingPicture {
                        ProgressView().controlSize(.small)
                        Text("Reading the Korean in this picture…").foregroundStyle(.secondary)
                    } else {
                        Text("Text read from this picture. Fix any mistakes, then Find Words.")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Remove Picture", systemImage: "xmark.circle.fill") { model.newText() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .help("Clear the picture and its text")
                }
                .padding(.horizontal, Space.margin)
                .padding(.vertical, Space.sm)
                Divider()
            }
            TextEditor(text: $model.draft)
                .font(.title3)
                .scrollContentBackground(.hidden)
                .padding(Space.lg)
                .focused($focused)
                .overlay {
                    // Clicks outside the buttons go through to the editor.
                    if model.draft.isEmpty && model.sourcePicture == nil {
                        MascotEmptyState(mood: .sleepy, title: "Paste some Korean to wake me up",
                                         message: "Subtitles, lyrics, a screenshot, or drop a subtitle file here.") {
                            Button { model.pasteFromClipboard() } label: { ShortcutLabel("Paste", keys: "⌘V") }
                                .buttonStyle(.honeyProminent)
                                .help("Paste Korean text or a screenshot from the clipboard (⌘V)")
                            Button { model.chooseFile() } label: { ShortcutLabel("Open…", keys: "⌘O") }
                                .help("Open a subtitle file or a picture with Korean text (⌘O)")
                        }
                    }
                }
                .accessibilityLabel("Korean text")
            Divider()
            HStack(spacing: Space.md) {
                if let error = model.findError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.secondary)
                        .symbolRenderingMode(.multicolor)
                    if !model.library.hasTranslations {
                        Button("Open Dictionaries") {
                            model.settingsTab = .dictionaries
                            openSettings()
                        }
                    }
                } else if model.isFinding {
                    ProgressView().controlSize(.small)
                    Text("Finding words…").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Open…", systemImage: "doc.viewfinder") { model.chooseFile() }
                    .help("Open a subtitle file or a picture with Korean text (⌘O)")
                Button("Find Words") { model.findWords() }
                    .buttonStyle(.honeyProminent)
                    .disabled(!model.canFindWords)
                    .help("Find the words in this text (⌘↩)")
            }
            .padding(.horizontal, Space.margin)
            .padding(.vertical, Space.md)
        }
        .overlay {
            if isDropTarget {
                RoundedRectangle.rounded(Radius.md)
                    .strokeBorder(.tint, lineWidth: 2)
                    .padding(Space.sm)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            model.open(url)
            return true
        } isTargeted: { isDropTarget = $0 }
        .onAppear {
            if !Snapshot.isRunning { focused = true }
            // ⌘V with a screenshot on the clipboard reads it; text pastes as usual.
            pasteMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
                      event.charactersIgnoringModifiers == "v", model.page == .mine, model.currentSessionID == nil else { return event }
                return model.pastePicture() ? nil : event
            }
        }
        .onPageShown { if !Snapshot.isRunning { focused = true } }
        .onDisappear {
            if let pasteMonitor { NSEvent.removeMonitor(pasteMonitor) }
            pasteMonitor = nil
        }
    }
}
