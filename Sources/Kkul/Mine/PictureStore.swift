import AppKit
import ImageIO
import KkulKit
import SwiftUI

/// Card pictures kept on this Mac (S-010).
///
/// Pixabay's picture links stop working after about a day (HTTP 400), so a word's
/// picture is downloaded once, while its link is fresh, and kept in
/// `Store.picturesURL`. A picture that was never downloaded and whose link has
/// expired gets a fresh link from Pixabay. Decoding and downloading run off the
/// main thread; decoded pictures stay in memory at the size a view asked for.
final class PictureStore {
    static let shared = PictureStore()

    private let folder: URL
    private let memory = NSCache<NSString, NSImage>()
    /// One load per word and size at a time, so the row and the inspector share it.
    private var loads: [String: Task<NSImage?, Never>] = [:]
    /// One file fetch per word at a time.
    private var fetches: [UUID: Task<URL?, Never>] = [:]

    private static let extensions = ["jpg", "jpeg", "png", "gif", "webp"]

    init(folder: URL = Store.picturesURL) {
        self.folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        memory.countLimit = 200
    }

    /// The word's picture, downsampled to `maxPixel`, or nil when there is none
    /// or it can't be loaded (offline, removed on Pixabay, no API key to refresh it).
    func image(for word: Word, maxPixel: CGFloat, finder: PictureFinder?) async -> NSImage? {
        let key = Self.key(word, maxPixel)
        if let cached = memory.object(forKey: key as NSString) { return cached }
        if let running = loads[key] { return await running.value }
        let task = Task<NSImage?, Never> {
            guard let file = await localFile(for: word, finder: finder) else { return nil }
            let image = await Self.decode(file, maxPixel: maxPixel)?.image
            if let image { memory.setObject(image, forKey: key as NSString) }
            return image
        }
        loads[key] = task
        let image = await task.value
        loads[key] = nil
        return image
    }

    /// The decoded picture when it's already in memory, so a row scrolled back
    /// into view draws it at once instead of a stand-in.
    func cachedImage(for word: Word, maxPixel: CGFloat) -> NSImage? {
        memory.object(forKey: Self.key(word, maxPixel) as NSString)
    }

    private static func key(_ word: Word, _ maxPixel: CGFloat) -> String {
        "\(word.uid.uuidString)|\(word.pictureURL)|\(Int(maxPixel))"
    }

    /// The picture's file on this Mac, downloading it (and refreshing an expired
    /// link) when needed. nil when the word has no picture or it can't be fetched.
    func localFile(for word: Word, finder: PictureFinder?) async -> URL? {
        guard !word.pictureURL.isEmpty, !word.pictureRemoved else { return nil }
        if let file = existingFile(for: word.uid) { return file }
        if let running = fetches[word.uid] { return await running.value }
        let task = Task<URL?, Never> { await fetch(word, finder: finder) }
        fetches[word.uid] = task
        let file = await task.value
        fetches[word.uid] = nil
        return file
    }

    /// Forgets a word's picture, on disk and in memory.
    func remove(_ uid: UUID) {
        if let file = existingFile(for: uid) { try? FileManager.default.removeItem(at: file) }
        memory.removeAllObjects()
    }

    private func existingFile(for uid: UUID) -> URL? {
        Self.extensions.lazy
            .map { self.folder.appending(path: "\(uid.uuidString).\($0)") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    private func fetch(_ word: Word, finder: PictureFinder?) async -> URL? {
        let uid = word.uid
        if let url = URL(string: word.pictureURL), let data = await Self.download(url) {
            return save(data, uid: uid, ext: url.pathExtension)
        }
        // The link expired (or broke): ask Pixabay for this word's picture again.
        guard let finder, let query = PictureFinder.query(for: word.shortTranslation),
              let fresh = try? await finder.find(query) else { return nil }
        guard !word.pictureRemoved else { return nil }
        word.pictureURL = fresh.absoluteString
        try? word.modelContext?.save()
        guard let data = await Self.download(fresh) else { return nil }
        return save(data, uid: uid, ext: fresh.pathExtension)
    }

    private func save(_ data: Data, uid: UUID, ext: String) -> URL? {
        let ext = Self.extensions.contains(ext.lowercased()) ? ext.lowercased() : "jpg"
        let file = folder.appending(path: "\(uid.uuidString).\(ext)")
        do {
            try data.write(to: file, options: .atomic)
            return file
        } catch {
            return nil
        }
    }

    /// The picture's bytes, or nil unless it's really a picture.
    nonisolated private static func download(_ url: URL) async -> Data? {
        let data: Data
        if url.isFileURL {
            guard let local = try? Data(contentsOf: url) else { return nil }
            data = local
        } else {
            var request = URLRequest(url: url)
            request.timeoutInterval = 20
            guard let (remote, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode ?? 200 == 200 else { return nil }
            data = remote
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0 else { return nil }
        return data
    }

    /// A decoded picture, handed from the background thread to the main thread.
    private struct Decoded: @unchecked Sendable {
        let image: NSImage
    }

    /// Decodes and downsamples on a background thread, so drawing it costs nothing.
    nonisolated private static func decode(_ file: URL, maxPixel: CGFloat) async -> Decoded? {
        await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: max(maxPixel, 1),
            ]
            guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
            return Decoded(image: NSImage(cgImage: cgImage, size: .zero))
        }.value
    }
}

/// A word's picture: a stand-in while it loads, then the picture, or a quiet
/// "no picture" mark when it can't be loaded. Never spins forever.
struct WordPicture<Loading: View, Missing: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.displayScale) private var displayScale
    let word: Word
    /// The longest side it's drawn at, in points.
    let maxSide: CGFloat
    var fill = false
    @ViewBuilder var loading: () -> Loading
    @ViewBuilder var missing: () -> Missing

    private enum Phase {
        case loading, loaded(NSImage), missing
    }

    @State private var phase = Phase.loading

    private var maxPixel: CGFloat { maxSide * max(displayScale, 1) }

    var body: some View {
        Group {
            switch phase {
            case .loading:
                if let cached = PictureStore.shared.cachedImage(for: word, maxPixel: maxPixel) {
                    Image(nsImage: cached)
                        .resizable()
                        .aspectRatio(contentMode: fill ? .fill : .fit)
                } else {
                    loading()
                }
            case .loaded(let image):
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: fill ? .fill : .fit)
            case .missing: missing()
            }
        }
        .task(id: "\(word.uid)|\(word.pictureURL)") {
            let image = await PictureStore.shared.image(for: word, maxPixel: maxPixel, finder: model.pictureFinder)
            guard !Task.isCancelled else { return }
            phase = image.map(Phase.loaded) ?? .missing
        }
    }
}
