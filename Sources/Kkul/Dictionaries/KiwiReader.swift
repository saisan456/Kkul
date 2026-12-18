import CryptoKit
import Foundation
import KkulKit

/// Which reader turns words in text into dictionary forms (S-037): Kkul's built-in rules
/// (Standard, the default) or Kiwi. Kiwi's model downloads once when picked (about 100 MB,
/// pinned and checksummed, like tools/fetch-kiwi.sh), then works offline. Until it's ready,
/// Kkul keeps reading with Standard.
@Observable
final class KiwiReader {
    enum State: Equatable {
        case notDownloaded
        case downloading(Double)
        case loading
        case ready
        case failed(String)
    }

    static let version = "v0.24.1"
    static let modelURL = URL(string: "https://github.com/bab2min/Kiwi/releases/download/v0.24.1/kiwi_model_v0.24.1_base.tgz")!
    static let modelSHA256 = "50d163e1af817444ef21f7ec5ea07ef69fb347282d57a6b49260f2039d4dc346"

    /// Kiwi picked (Settings › Dictionaries, the tour).
    var usesKiwi: Bool = !Store.isOverridden && UserDefaults.standard.bool(forKey: "reader.kiwi") {
        didSet {
            if !Store.isOverridden { UserDefaults.standard.set(usesKiwi, forKey: "reader.kiwi") }
            usesKiwi ? prepare() : unload()
        }
    }
    private(set) var state: State = .notDownloaded
    /// The loaded analyzer, while Kiwi is picked and ready.
    private(set) var analyzer: KiwiAnalyzer?

    @ObservationIgnored private var task: Task<Void, Never>?
    /// When Kiwi last read something; after `idleLimit` without use it's let go to free memory.
    @ObservationIgnored private var lastUsed = Date()
    @ObservationIgnored private var idleWatch: Task<Void, Never>?
    static let idleLimit: TimeInterval = 600

    init() {
        if isDownloaded { state = .ready }
        if usesKiwi { prepare() }
    }

    /// The analyzer to read with now, or nil for Standard. Using it keeps it loaded; after an
    /// idle unload it loads again in the background, and this one read uses Standard.
    func analyzerForUse() -> KiwiAnalyzer? {
        guard usesKiwi else { return nil }
        lastUsed = Date()
        if analyzer == nil, isDownloaded, task == nil { prepare() }
        return analyzer
    }

    /// Lets the model go from memory; the next use loads it again.
    func sleep() {
        analyzer = nil
        idleWatch?.cancel()
        idleWatch = nil
    }

    /// Lets Kiwi's model go after a while without use (it holds a few hundred MB).
    private func watchIdle() {
        idleWatch?.cancel()
        idleWatch = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard analyzer != nil else { continue }
                if Date().timeIntervalSince(lastUsed) > Self.idleLimit {
                    sleep()
                    return
                }
            }
        }
    }

    /// Where the model lives: next to the database, or APP_KIWI_MODEL for tests and snapshots.
    var folder: URL {
        if let path = ProcessInfo.processInfo.environment["APP_KIWI_MODEL"], !path.isEmpty { return URL(fileURLWithPath: path) }
        if Store.isOverridden { return URL(fileURLWithPath: Store.url.path + "-kiwi", isDirectory: true) }
        return Store.url.deletingLastPathComponent().appending(path: "Kiwi", directoryHint: .isDirectory)
    }

    var isDownloaded: Bool { FileManager.default.fileExists(atPath: folder.appending(path: "sj.morph").path) }

    /// The model's size on disk, for Settings.
    var sizeOnDisk: Int64 {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.fileSizeKey])
        var total: Int64 = 0
        while let file = files?.nextObject() as? URL {
            total += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }

    /// Downloads the model if needed, then loads it in the background (about 3 s).
    func prepare() {
        guard task == nil else { return }
        task = Task {
            defer { task = nil }
            if !isDownloaded {
                state = .downloading(0)
                do {
                    try await download()
                } catch {
                    state = .failed(Self.describe(error))
                    return
                }
            }
            guard usesKiwi else { state = .ready; return }
            state = .loading
            let folder = folder
            let loaded = await Task.detached(priority: .utility) { try? KiwiAnalyzer(modelFolder: folder) }.value
            guard usesKiwi else { state = .ready; return }
            if let loaded {
                analyzer = loaded
                lastUsed = Date()
                watchIdle()
                state = .ready
            } else {
                state = .failed("Kiwi's model couldn't be opened. Remove it and download it again.")
            }
        }
    }

    /// Try Again after a failed download.
    func retry() {
        state = isDownloaded ? .ready : .notDownloaded
        prepare()
    }

    /// Frees the memory; the model stays on disk.
    private func unload() {
        task?.cancel()
        task = nil
        analyzer = nil
        state = isDownloaded ? .ready : .notDownloaded
    }

    /// Deletes the model and goes back to Standard.
    func remove() {
        usesKiwi = false
        // A model passed in for tests (Vendor/kiwi-model) is never deleted.
        guard ProcessInfo.processInfo.environment["APP_KIWI_MODEL"]?.isEmpty ?? true else { return }
        try? FileManager.default.removeItem(at: folder)
        state = .notDownloaded
    }

    private func download() async throws {
        let (file, _) = try await URLSession.shared.download(from: Self.modelURL, delegate: Progress { [weak self] fraction in
            Task { @MainActor in
                if case .downloading = self?.state { self?.state = .downloading(fraction) }
            }
        })
        defer { try? FileManager.default.removeItem(at: file) }
        guard try await Self.sha256(of: file) == Self.modelSHA256 else { throw ReaderError.checksum }
        let destination = folder
        try await Self.unpack(file, into: destination)
    }

    @concurrent
    nonisolated private static func sha256(of file: URL) async throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Unpacks the archive (models/base/…) and keeps just the model folder.
    @concurrent
    nonisolated private static func unpack(_ archive: URL, into destination: URL) async throws {
        let manager = FileManager.default
        let scratch = manager.temporaryDirectory.appending(path: "kkul-kiwi-\(UUID().uuidString)")
        try manager.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: scratch) }
        let tar = Process()
        tar.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        tar.arguments = ["-xzf", archive.path, "-C", scratch.path]
        try tar.run()
        tar.waitUntilExit()
        guard tar.terminationStatus == 0 else { throw ReaderError.unpack }
        let files = manager.enumerator(at: scratch, includingPropertiesForKeys: nil)
        var model: URL?
        while model == nil, let file = files?.nextObject() as? URL {
            if file.lastPathComponent == "sj.morph" { model = file.deletingLastPathComponent() }
        }
        guard let model else { throw ReaderError.unpack }
        try? manager.removeItem(at: destination)
        try manager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try manager.moveItem(at: model, to: destination)
    }

    private static func describe(_ error: Error) -> String {
        if let error = error as? ReaderError { return error.localizedDescription }
        if (error as? URLError)?.code == .notConnectedToInternet { return "No internet. Kkul keeps reading with Standard." }
        return "The download didn't finish. Kkul keeps reading with Standard."
    }

    enum ReaderError: LocalizedError {
        case checksum, unpack
        var errorDescription: String? {
            switch self {
            case .checksum: "The download didn't match Kiwi's published file, so Kkul threw it away."
            case .unpack: "Kiwi's download couldn't be unpacked."
            }
        }
    }

    /// Reports download progress, 0 to 1.
    private final class Progress: NSObject, URLSessionTaskDelegate, Sendable {
        let report: @Sendable (Double) -> Void
        init(_ report: @escaping @Sendable (Double) -> Void) { self.report = report }

        func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
            let observation = task.progress.observe(\.fractionCompleted) { [report] progress, _ in report(progress.fractionCompleted) }
            objc_setAssociatedObject(task, "kkulProgress", observation, .OBJC_ASSOCIATION_RETAIN)
        }
    }
}
