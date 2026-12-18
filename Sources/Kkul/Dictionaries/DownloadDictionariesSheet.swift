import KkulKit
import SwiftUI

/// Download Dictionaries (⇧⌘D): Kkul's selection of open dictionaries, ticked by what's
/// recommended, each with what it adds, its size, source, and license. Opened from
/// Settings › Dictionaries, the tour, and the File menu.
struct DownloadDictionariesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<String> = Set(DictionaryCatalog.items.filter(\.isRecommended).map(\.id))

    private var downloads: DictionaryDownloads { model.downloads }
    private var toGet: [DictionaryCatalog.Item] {
        DictionaryCatalog.items.filter { chosen.contains($0.id) && downloads.state(of: $0) == nil && !downloads.isAdded($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.lg) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text("Download Dictionaries").font(.title2.weight(.bold))
                Text("Free dictionaries made from open data. Kkul checks each file, then adds it like one you import.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                ForEach(Array(DictionaryCatalog.items.enumerated()), id: \.element.id) { index, item in
                    if index > 0 { Divider().padding(.leading, Space.md) }
                    DownloadRow(item: item, isChosen: Binding(
                        get: { chosen.contains(item.id) },
                        set: { on in if on { chosen.insert(item.id) } else { chosen.remove(item.id) } }))
                }
            }
            .card()
            .gridProbe("download-list", area: "download-sheet")
            Text("From the National Institute of Korean Language's 한국어기초사전 (CC BY-SA 2.0 KR) and Hermit Dave's FrequencyWords (CC BY-SA 4.0).")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Space.md) {
                Link("About These Dictionaries", destination: DictionaryCatalog.releaseURL)
                    .font(.subheadline)
                    .help("Open the release page with the files, their checksums, and how they're made")
                Spacer()
                Button(downloads.isBusy ? "Close" : "Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .help(downloads.isBusy ? "Close this; downloads keep going" : "Close without downloading")
                Button(toGet.isEmpty ? "Download" : "Download \(toGet.count)") {
                    downloads.download(toGet)
                }
                .buttonStyle(.honeyProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(toGet.isEmpty)
                .help("Download and add the ticked dictionaries")
            }
        }
        .padding(Space.xxl)
        .frame(width: Layout.settingsWidth)
        .gridArea("download-sheet", inset: Space.xxl)
        .warmCanvas()
        .fitsContent()
        .noInitialFocus()
    }
}

private struct DownloadRow: View {
    @Environment(AppModel.self) private var model
    let item: DictionaryCatalog.Item
    @Binding var isChosen: Bool

    var body: some View {
        let isAdded = model.downloads.isAdded(item)
        let state = model.downloads.state(of: item)
        HStack(alignment: .top, spacing: Space.md) {
            if isAdded {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Palette.levelBeginner)
                    .frame(width: Space.lg)
                    .help("Already in Kkul")
            } else {
                Toggle(item.title, isOn: $isChosen)
                    .toggleStyle(.honeyCheckbox)
                    .labelsHidden()
                    .disabled(state != nil)
            }
            VStack(alignment: .leading, spacing: Space.xs / 2) {
                HStack(spacing: Space.sm) {
                    Text(item.title).font(.headline)
                    KindTag(title: item.japanese ? "Translations · Japanese" : item.kind.title, color: color)
                }
                Text(item.purpose)
                switch state {
                case .downloading(let fraction):
                    ProgressView(value: fraction).tint(Palette.accent)
                case .waiting:
                    Text("Waiting…").font(.subheadline).foregroundStyle(.secondary)
                case .importing:
                    Text("Adding…").font(.subheadline).foregroundStyle(.secondary)
                case .failed(let reason):
                    Text(reason).font(.subheadline).foregroundStyle(.secondary)
                case nil:
                    Text(isAdded ? "Added · \(item.source)" : "\(item.bytes.formatted(.byteCount(style: .file))) · \(item.source) · \(item.license)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, Space.sm)
        .contentShape(.rect)
        .onTapGesture { if !isAdded && state == nil { isChosen.toggle() } }
    }

    private var color: Color {
        switch item.kind {
        case .translations: Palette.levelBeginner
        case .frequency: Palette.levelIntermediate
        case .pronunciation: Palette.levelAdvanced
        }
    }
}
