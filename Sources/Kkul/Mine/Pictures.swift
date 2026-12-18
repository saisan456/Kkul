import Foundation
import KkulKit

/// Automatic pictures from Pixabay (S-010).
extension AppModel {
    var pictureFinder: PictureFinder? {
        guard addsPictures, !pixabayKey.isEmpty else { return nil }
        let base = ProcessInfo.processInfo.environment["APP_PIXABAY_URL"].flatMap(URL.init(string:)) ?? PictureFinder.defaultURL
        return PictureFinder(key: pixabayKey, baseURL: base)
    }

    /// Finds a picture for every new word that has none yet, a few at a time.
    func findPictures() async {
        guard addsPictures else { return }
        guard let finder = pictureFinder else {
            pictureProblem = "No pictures: add a free Pixabay API key in Settings > Cards."
            return
        }
        let words = (currentSession?.words ?? []).filter {
            $0.pictureURL.isEmpty && !$0.pictureRemoved && ($0.wordStatus == .new || $0.wordStatus == .notChecked)
        }
        let queries = words.compactMap { word in PictureFinder.query(for: word.shortTranslation).map { (word.uid, $0) } }
        guard !queries.isEmpty else { return }
        isFindingPictures = true
        defer { isFindingPictures = false }
        pictureProblem = nil
        var problem: String?
        for start in stride(from: 0, to: queries.count, by: 4) {
            let batch = queries[start..<min(start + 4, queries.count)]
            let found = await withTaskGroup(of: (UUID, Result<URL?, Error>).self) { group in
                for (id, query) in batch {
                    group.addTask { do { return (id, .success(try await finder.find(query))) } catch { return (id, .failure(error)) } }
                }
                var results: [(UUID, Result<URL?, Error>)] = []
                for await result in group { results.append(result) }
                return results
            }
            var gotPictures: [Word] = []
            for (id, result) in found {
                switch result {
                case .success(let url):
                    guard let word = words.first(where: { $0.uid == id }) else { continue }
                    word.pictureURL = url?.absoluteString ?? ""
                    if url != nil { gotPictures.append(word) }
                case .failure(let error): problem = "No pictures: \(error.localizedDescription)"
                }
            }
            // Keep each picture now, while Pixabay's link works (it expires in about a day).
            for word in gotPictures {
                Task { _ = await PictureStore.shared.localFile(for: word, finder: finder) }
            }
            if problem != nil { break }
        }
        pictureProblem = problem
        try? container.mainContext.save()
    }

    func removePicture(_ word: Word) {
        PictureStore.shared.remove(word.uid)
        word.pictureURL = ""
        word.pictureRemoved = true
        try? container.mainContext.save()
    }
}
