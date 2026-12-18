import CryptoKit
import Foundation
import KkulKit

/// Downloads dictionaries from Kkul's selection (DictionaryCatalog): each file is fetched,
/// checked against its published SHA-256, and handed to the library's importer, which shows
/// its progress like any import. One download at a time, in the catalog's order.
@Observable
final class DictionaryDownloads {
    enum State: Equatable {
        case waiting
        case downloading(Double)
        /// Downloaded and checked; the library is importing it.
        case importing
        case failed(String)
    }

    private(set) var states: [String: State] = [:]
    @ObservationIgnored private var task: Task<Void, Never>?
    private let library: DictionaryLibrary
    /// Where files come from instead of the release: the self-test's folder.
    @ObservationIgnored var sourceFolder: URL?

    init(library: DictionaryLibrary) {
        self.library = library
    }

    func isAdded(_ item: DictionaryCatalog.Item) -> Bool {
        DictionaryCatalog.isAdded(item, in: library.dictionaries)
    }

    var isBusy: Bool {
        states.values.contains { if case .failed = $0 { false } else { true } }
            || library.jobs.contains { $0.error == nil }
    }

    func state(of item: DictionaryCatalog.Item) -> State? {
        if isAdded(item) { return nil }
        if case .importing = states[item.id], !library.jobs.contains(where: { $0.fileName == item.file }) {
            return nil // finished, or failed in the library (its row says why)
        }
        return states[item.id]
    }

    func download(_ items: [DictionaryCatalog.Item]) {
        let items = items.filter { !isAdded($0) }
        for item in items { states[item.id] = .waiting }
        let previous = task
        task = Task {
            await previous?.value
            for item in items where !Task.isCancelled {
                states[item.id] = .downloading(0)
                do {
                    let file = try await fetch(item)
                    states[item.id] = .importing
                    library.importFiles([file])
                } catch is CancellationError {
                    states[item.id] = nil
                } catch {
                    states[item.id] = .failed(Self.describe(error))
                }
            }
        }
    }

    /// Waits for the downloads started so far (the self-test).
    func finish() async {
        await task?.value
    }

    /// Downloads into a folder of its own (the importer reads it later) and checks it.
    private func fetch(_ item: DictionaryCatalog.Item) async throws -> URL {
        let source = DictionaryCatalog.url(of: item, folder: sourceFolder)
        let folder = FileManager.default.temporaryDirectory.appending(path: "kkul-download-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = folder.appending(path: item.file)
        if source.isFileURL {
            try FileManager.default.copyItem(at: source, to: destination)
        } else {
            let id = item.id
            let (file, response) = try await URLSession.shared.download(from: source, delegate: DownloadProgress { [weak self] fraction in
                Task { @MainActor in
                    if case .downloading = self?.states[id] { self?.states[id] = .downloading(fraction) }
                }
            })
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw DownloadError.missing }
            try FileManager.default.moveItem(at: file, to: destination)
        }
        try Task.checkCancellation()
        guard try await Self.sha256(of: destination) == item.sha256 else {
            try? FileManager.default.removeItem(at: folder)
            throw DownloadError.checksum
        }
        return destination
    }

    @concurrent
    nonisolated private static func sha256(of file: URL) async throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func describe(_ error: Error) -> String {
        if let error = error as? DownloadError { return error.localizedDescription }
        if (error as? URLError)?.code == .notConnectedToInternet { return "No internet connection." }
        return "The download didn't finish."
    }

    enum DownloadError: LocalizedError {
        case checksum, missing
        var errorDescription: String? {
            switch self {
            case .checksum: "The file didn't match the published one, so Kkul threw it away."
            case .missing: "The file isn't on the server."
            }
        }
    }

    /// Reports download progress, 0 to 1.
    private final class DownloadProgress: NSObject, URLSessionTaskDelegate, Sendable {
        let report: @Sendable (Double) -> Void
        init(_ report: @escaping @Sendable (Double) -> Void) { self.report = report }

        func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
            let observation = task.progress.observe(\.fractionCompleted) { [report] progress, _ in report(progress.fractionCompleted) }
            objc_setAssociatedObject(task, "kkulProgress", observation, .OBJC_ASSOCIATION_RETAIN)
        }
    }
}
