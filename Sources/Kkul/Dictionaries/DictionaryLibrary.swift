import AppKit
import Foundation
import KkulKit
import UniformTypeIdentifiers

/// The imported dictionaries and any imports in progress, for the Dictionaries page.
@Observable
final class DictionaryLibrary {
    /// An import in progress, or one that failed.
    struct ImportJob: Identifiable {
        let id = UUID()
        let fileName: String
        var fraction: Double = 0
        var entries = 0
        var error: String?
        /// Waiting for another import to finish.
        var isWaiting = true
        @ObservationIgnored var task: Task<Void, Never>?
    }

    private(set) var dictionaries: [DictionaryInfo] = []
    var jobs: [ImportJob] = []
    /// Bumped whenever the set of enabled words changes, so the Mine page can look again.
    private(set) var revision = 0
    let url: URL
    @ObservationIgnored private var store: DictionaryStore?
    /// The last import started. Each import waits for it, so only one writes at a time.
    @ObservationIgnored private var lastImport: Task<Void, Never>?

    /// Where the user keeps Yomichan dictionaries. Only touched when they ask for it:
    /// the first look into ~/Documents makes macOS ask for permission.
    static let yomichanFolder = URL.documentsDirectory.appending(path: "Yomichan/Yomichan Dictionaries/Korean")

    /// Imports the Yomichan folder, or asks for the zips when it isn't there.
    func importYomichanFolder() {
        if FileManager.default.fileExists(atPath: Self.yomichanFolder.path) {
            importFolder(Self.yomichanFolder)
        } else {
            chooseAndImport()
        }
    }

    init(url: URL) {
        self.url = url
        do {
            store = try DictionaryStore(url: url)
        } catch {
            jobs.append(ImportJob(fileName: url.lastPathComponent, error: error.localizedDescription))
        }
        reload()
    }

    var hasTranslations: Bool { dictionaries.contains { $0.kind == .translations && $0.isEnabled } }

    func reload() {
        dictionaries = (try? store?.dictionaries()) ?? []
        revision += 1
    }

    // MARK: Import

    /// Shows an open panel, starting in the Yomichan folder when there is one.
    func chooseAndImport() {
        let panel = NSOpenPanel()
        panel.title = "Import Dictionary"
        panel.prompt = "Import"
        panel.message = "Choose one or more Yomichan dictionary .zip files."
        panel.allowedContentTypes = [.zip]
        panel.allowsMultipleSelection = true
        panel.directoryURL = Self.yomichanFolder
        guard panel.runModal() == .OK else { return }
        importFiles(panel.urls)
    }

    /// Imports every dictionary zip in a folder, skipping zips of zips (like the Japanese bundle).
    func importFolder(_ folder: URL) {
        let zips = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension.lowercased() == "zip" && Self.hasIndex($0) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        let imported = Set(dictionaries.map(\.title))
        importFiles(zips.filter { !imported.contains(Self.title(of: $0) ?? "") })
    }

    /// True when the zip has index.json at its top, so it is one dictionary.
    nonisolated static func hasIndex(_ zip: URL) -> Bool {
        title(of: zip) != nil
    }

    nonisolated static func title(of zip: URL) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-p", zip.path, "index.json"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["title"] as? String
    }

    func importFiles(_ urls: [URL]) {
        for file in urls where file.pathExtension.lowercased() == "zip" {
            let job = ImportJob(fileName: file.lastPathComponent)
            let id = job.id
            jobs.append(job)
            let storeURL = url
            let previous = lastImport
            let task = Task {
                await previous?.value
                guard !Task.isCancelled else {
                    jobs.removeAll { $0.id == id }
                    return
                }
                update(id) { $0.isWaiting = false }
                let result = await Self.runImport(file: file, storeURL: storeURL) { progress in
                    Task { @MainActor in self.update(id) { $0.fraction = progress.fraction; $0.entries = progress.entries } }
                }
                switch result {
                case .success:
                    jobs.removeAll { $0.id == id }
                    store?.clearCachesForReload()
                    reload()
                case .failure(let error) where error is CancellationError:
                    jobs.removeAll { $0.id == id }
                case .failure(let error):
                    update(id) { $0.error = error.localizedDescription }
                }
            }
            jobs[jobs.count - 1].task = task
            lastImport = task
        }
    }

    /// Runs off the main thread with its own database connection.
    @concurrent
    nonisolated private static func runImport(file: URL, storeURL: URL,
                                              progress: @escaping @Sendable (YomichanImporter.Progress) -> Void) async -> Result<[DictionaryInfo], Error> {
        do {
            let store = try DictionaryStore(url: storeURL)
            return .success(try YomichanImporter(store: store).importAny(at: file, progress: progress))
        } catch {
            return .failure(error)
        }
    }

    func cancel(_ job: ImportJob) {
        job.task?.cancel()
    }

    func dismiss(_ job: ImportJob) {
        jobs.removeAll { $0.id == job.id }
    }

    private func update(_ id: UUID, _ change: (inout ImportJob) -> Void) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        change(&jobs[index])
    }

    // MARK: Edit

    func setEnabled(_ enabled: Bool, _ dictionary: DictionaryInfo) {
        try? store?.setEnabled(enabled, id: dictionary.id)
        reload()
    }

    /// Reorders by drag on the Dictionaries page; translations come from the first dictionary that has the word.
    func move(from source: IndexSet, to destination: Int) {
        var list = dictionaries
        list.move(fromOffsets: source, toOffset: destination)
        try? store?.setOrder(list.map(\.id))
        reload()
    }

    func remove(_ dictionary: DictionaryInfo) {
        try? store?.remove(id: dictionary.id)
        reload()
    }

    /// A fresh connection for work off the main thread (finding words).
    nonisolated func makeStore() throws -> DictionaryStore {
        try DictionaryStore(url: url)
    }

    /// The main-thread connection, for seed data.
    var mainStore: DictionaryStore? { store }
}
