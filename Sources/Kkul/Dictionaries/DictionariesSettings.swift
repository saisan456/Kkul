import KkulKit
import SwiftUI
import UniformTypeIdentifiers

/// Imported Yomichan dictionaries (S-001), in Settings > Dictionaries.
/// A list, not a Form, so rows keep drag to reorder and the delete key.
struct DictionariesSettings: View {
    @Environment(AppModel.self) private var model
    @State private var selection: Int64?
    @State private var removing: DictionaryInfo?
    @State private var isDropTarget = false
    @State private var showsDownloads = false

    private var library: DictionaryLibrary { model.library }

    var body: some View {
        VStack(spacing: 0) {
            WordReaderSection()
            Divider()
            list
            Divider()
            HStack(spacing: Space.md) {
                Text("Drag to change the order. Translations come from the first dictionary that has the word.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Download…", systemImage: "arrow.down.circle") { showsDownloads = true }
                    .help("Download free dictionaries from Kkul's selection (⇧⌘D)")
                Button("Import…", systemImage: "plus") { library.chooseAndImport() }
                    .help("Import a Yomichan dictionary .zip (⇧⌘I)")
            }
            .padding(.horizontal, Space.lg)
            .padding(.vertical, Space.md)
        }
        .sheet(isPresented: $showsDownloads) { DownloadDictionariesSheet() }
    }

    private var list: some View {
        List(selection: $selection) {
            ForEach(library.jobs) { job in
                ImportJobRow(job: job)
            }
            ForEach(library.dictionaries) { dictionary in
                DictionaryRow(dictionary: dictionary)
                    .tag(dictionary.id)
                    .contextMenu {
                        Button(dictionary.isEnabled ? "Turn Off" : "Turn On") {
                            library.setEnabled(!dictionary.isEnabled, dictionary)
                        }
                        Divider()
                        Button("Remove Dictionary…", role: .destructive) { removing = dictionary }
                    }
            }
            .onMove { library.move(from: $0, to: $1) }
        }
        .onDeleteCommand {
            removing = library.dictionaries.first { $0.id == selection }
        }
        .overlay {
            if library.dictionaries.isEmpty && library.jobs.isEmpty {
                ContentUnavailableView {
                    Label("No Dictionaries", systemImage: DictionariesSettings.symbol)
                } description: {
                    Text("Kkul looks words up in Yomichan or Yomitan dictionaries. Download free ones from Kkul's selection, or import your own.")
                } actions: {
                    Button("Download Dictionaries…") { showsDownloads = true }
                        .buttonStyle(.honeyProminent)
                        .help("Choose from free dictionaries: English, Japanese, frequency, pronunciation")
                    Button("Import Dictionary…") { library.chooseAndImport() }
                        .help("Import Yomichan dictionary .zip files you have")
                }
            }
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
            let zips = urls.filter { $0.pathExtension.lowercased() == "zip" }
            library.importFiles(zips)
            return !zips.isEmpty
        } isTargeted: { isDropTarget = $0 }
        .confirmationDialog("Remove \(removing?.title ?? "")?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), presenting: removing) { dictionary in
            Button("Remove", role: .destructive) { library.remove(dictionary) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Its words are removed from Kkul. You can import the .zip again later.")
        }
    }
}

extension DictionariesSettings {
    static let symbol = "books.vertical"
}

private struct DictionaryRow: View {
    @Environment(AppModel.self) private var model
    let dictionary: DictionaryInfo

    var body: some View {
        HStack(spacing: Space.md) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(dictionary.isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                .frame(width: Space.xxl + Space.xs)
            VStack(alignment: .leading, spacing: Space.xs / 2) {
                Text(dictionary.title)
                    .font(.headline)
                Text(subtitle)
                    .help("Drag to change the order: translations come from the first dictionary that has the word.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("On", isOn: Binding(
                get: { dictionary.isEnabled },
                set: { model.library.setEnabled($0, dictionary) }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            .help(dictionary.isEnabled ? "Turn off \(dictionary.title)" : "Turn on \(dictionary.title)")
        }
        .padding(.vertical, Space.xs)
        .opacity(dictionary.isEnabled ? 1 : 0.6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(dictionary.title), \(dictionary.kind.title), \(dictionary.entryCount) words, \(dictionary.isEnabled ? "on" : "off")")
    }

    private var subtitle: String {
        var kind = dictionary.kind.title
        if dictionary.kind == .translations, let language = dictionary.languageName { kind += " (\(language))" }
        var text = "\(kind) · \(dictionary.entryCount.formatted()) words"
        if dictionary.kind == .translations, dictionary.language == "ja" {
            text += " · Adds a second, Japanese translation"
        }
        return text
    }

    private var symbol: String {
        switch dictionary.kind {
        case .translations: "character.book.closed"
        case .frequency: "chart.bar"
        case .pronunciation: "waveform"
        }
    }
}

private struct ImportJobRow: View {
    @Environment(AppModel.self) private var model
    let job: DictionaryLibrary.ImportJob

    var body: some View {
        HStack(spacing: Space.md) {
            Image(systemName: job.error == nil ? "arrow.down.doc" : "exclamationmark.triangle.fill")
                .font(.title2)
                .foregroundStyle(job.error == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
                .frame(width: Space.xxl + Space.xs)
            VStack(alignment: .leading, spacing: Space.xs) {
                if let error = job.error {
                    Text("Unable to import \(job.fileName)")
                        .font(.headline)
                    Text(error)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Importing \(job.fileName)")
                        .font(.headline)
                    ProgressView(value: job.fraction)
                    Text(job.isWaiting ? "Waiting for the import before it…" : job.entries == 0 ? "Unpacking…" : "\(job.entries.formatted()) words")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            Spacer()
            if job.error == nil {
                Button("Cancel") { model.library.cancel(job) }
            } else {
                Button("Dismiss") { model.library.dismiss(job) }
            }
        }
        .padding(.vertical, Space.xs)
    }
}

/// Settings › Dictionaries › Word reader (S-037): Standard or Kiwi, Kiwi's download and model,
/// and Remove to free the space.
struct WordReaderSection: View {
    @Environment(AppModel.self) private var model
    @State private var confirmsRemove = false

    var body: some View {
        let reader = model.reader
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(spacing: Space.md) {
                Text("Read words with").font(.headline)
                Spacer()
                HoneySegmented("Read words with", selection: Binding(get: { reader.usesKiwi }, set: { reader.usesKiwi = $0 }),
                               options: [.init(false, "Standard"), .init(true, "Kiwi")])
                .fixedSize()
                .help("Standard is built in. Kiwi reads the whole sentence and downloads once (about 100 MB).")
            }
            if reader.usesKiwi || reader.isDownloaded {
                HStack(spacing: Space.sm) {
                    switch reader.state {
                    case .downloading(let fraction):
                        Text("Downloading Kiwi").font(.callout)
                        ProgressView(value: fraction).tint(Palette.accent)
                        Text("\(Int(fraction * 100)) of 100 MB").font(.callout).monospacedDigit().foregroundStyle(.secondary)
                    case .loading:
                        ProgressView().controlSize(.small)
                        Text("Getting Kiwi ready…").font(.callout)
                        Spacer()
                    case .failed(let reason):
                        Text(reason).font(.callout).foregroundStyle(.secondary)
                        Spacer()
                        Button("Try Again") { reader.retry() }
                    case .ready, .notDownloaded:
                        Text(reader.isDownloaded ? "Kiwi model · \(reader.sizeOnDisk.formatted(.byteCount(style: .file)))" : "Kiwi model · not downloaded")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        if reader.isDownloaded {
                            Button("Remove…") { confirmsRemove = true }
                                .help("Delete Kiwi's model and read with Standard")
                        }
                    }
                }
            }
            Text("Kiwi reads the whole sentence, so ambiguous forms, irregular verbs and missing spaces come out right. Standard is built in and needs no download.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Space.lg)
        .padding(.vertical, Space.md)
        .confirmationDialog("Remove Kiwi's model?", isPresented: $confirmsRemove) {
            Button("Remove", role: .destructive) { reader.remove() }
        } message: {
            Text("Kkul goes back to Standard. You can download Kiwi again any time.")
        }
    }
}
