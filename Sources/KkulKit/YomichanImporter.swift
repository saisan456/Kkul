import Foundation

/// Imports a Yomichan/Yomitan dictionary zip into a DictionaryStore.
/// Reads term banks (translations) and term meta banks (frequency, pronunciation).
public struct YomichanImporter {
    public struct Progress: Sendable {
        /// 0 to 1, by bytes of JSON read.
        public var fraction: Double
        public var entries: Int
    }

    let store: DictionaryStore

    public init(store: DictionaryStore) {
        self.store = store
    }

    /// Imports a dictionary zip, or every Korean dictionary inside a zip of zips.
    /// Throws DictionaryError, or CancellationError; a cancelled dictionary is not kept.
    @discardableResult
    public func importAny(at zip: URL, progress: (Progress) -> Void = { _ in }) throws -> [DictionaryInfo] {
        let name = zip.lastPathComponent
        let folder = FileManager.default.temporaryDirectory.appending(path: "kkul-import-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try unzip(zip, to: folder, name: name)
        if FileManager.default.fileExists(atPath: folder.appending(path: "index.json").path) {
            return [try importFolder(folder, name: name, progress: progress)]
        }
        // A bundle: zips inside the zip.
        let inner = (FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? [])
            .filter { $0.pathExtension.lowercased() == "zip" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard !inner.isEmpty else { throw DictionaryError.notYomichan(name) }
        var imported: [DictionaryInfo] = []
        var skipped: [String] = []
        for (index, file) in inner.enumerated() {
            try Task.checkCancellation()
            let sub = folder.appending(path: "inner-\(index)")
            do {
                try unzip(file, to: sub, name: file.lastPathComponent)
                imported.append(try importFolder(sub, name: file.lastPathComponent) { part in
                    progress(Progress(fraction: (Double(index) + part.fraction) / Double(inner.count), entries: part.entries))
                })
            } catch DictionaryError.empty(_) {
                skipped.append(Self.title(in: sub) ?? file.deletingPathExtension().lastPathComponent)
            } catch DictionaryError.notYomichan(_), DictionaryError.notAZip(_) {
                skipped.append(file.deletingPathExtension().lastPathComponent)
            }
            try? FileManager.default.removeItem(at: sub)
        }
        if imported.isEmpty { throw DictionaryError.bundleWithoutKorean(name, skipped) }
        return imported
    }

    /// Imports one dictionary zip and returns it.
    @discardableResult
    public func importZip(at zip: URL, progress: (Progress) -> Void = { _ in }) throws -> DictionaryInfo {
        let name = zip.lastPathComponent
        let folder = FileManager.default.temporaryDirectory.appending(path: "kkul-import-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try unzip(zip, to: folder, name: name)
        return try importFolder(folder, name: name, progress: progress)
    }

    private static func title(in folder: URL) -> String? {
        guard let data = try? Data(contentsOf: folder.appending(path: "index.json")),
              let info = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return info["title"] as? String
    }

    private func importFolder(_ folder: URL, name: String, progress: (Progress) -> Void) throws -> DictionaryInfo {
        let index = folder.appending(path: "index.json")
        guard let indexData = try? Data(contentsOf: index),
              let info = try? JSONSerialization.jsonObject(with: indexData) as? [String: Any],
              let title = info["title"] as? String else {
            throw DictionaryError.notYomichan(name)
        }
        let revision = (info["revision"] as? String) ?? ""
        let format = (info["format"] as? Int) ?? (info["version"] as? Int) ?? 3

        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        let termFiles = files.filter { $0.lastPathComponent.hasPrefix("term_bank_") && $0.pathExtension == "json" }.sorted(by: Self.bankOrder)
        let metaFiles = files.filter { $0.lastPathComponent.hasPrefix("term_meta_bank_") && $0.pathExtension == "json" }.sorted(by: Self.bankOrder)
        guard !termFiles.isEmpty || !metaFiles.isEmpty else { throw DictionaryError.notYomichan(name) }

        // Look at the first bank before anything else, so a Japanese dictionary is turned down at once.
        if let first = (termFiles + metaFiles).first {
            let rows = try Self.readArray(first, name: name)
            guard rows.contains(where: { (($0 as? [Any])?.first as? String).map(Hangul.isAllSyllables) == true }) else {
                throw DictionaryError.empty(name)
            }
        }
        let kind: DictionaryInfo.Kind = !termFiles.isEmpty ? .translations
            : try metaFiles.contains { try Self.peekMode($0) == "freq" } ? .frequency : .pronunciation
        let sizes = (termFiles + metaFiles).map { Double((try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 1) }
        let totalBytes = max(sizes.reduce(0, +), 1)

        let id = try store.beginDictionary(title: title, revision: revision, kind: kind)
        do {
            var count = 0
            var bytesDone = 0.0
            for (offset, file) in (termFiles + metaFiles).enumerated() {
                try Task.checkCancellation()
                let rows = try Self.readArray(file, name: name)
                let isMeta = offset >= termFiles.count
                for row in rows {
                    guard let row = row as? [Any] else { continue }
                    if isMeta { count += try insertMeta(row, dict: id) } else { count += try insertTerm(row, dict: id, format: format) }
                    if count % 20_000 == 0 {
                        try Task.checkCancellation()
                        progress(Progress(fraction: bytesDone / totalBytes, entries: count))
                    }
                }
                bytesDone += sizes[offset]
                progress(Progress(fraction: bytesDone / totalBytes, entries: count))
            }
            guard count > 0 else { throw DictionaryError.empty(name) }
            try store.finishDictionary(id, count: count)
            return try store.dictionaries().first { $0.id == id }!
        } catch {
            store.abandonDictionary()
            throw error
        }
    }

    // MARK: Rows

    private func insertTerm(_ row: [Any], dict: Int64, format: Int) throws -> Int {
        guard row.count >= 6, let term = row[0] as? String, Hangul.isAllSyllables(term) else { return 0 }
        var tags = ((row[2] as? String) ?? "").split(separator: " ").map(String.init)
        if row.count > 7, let termTags = row[7] as? String { tags += termTags.split(separator: " ").map(String.init) }
        let levels = ["초급", "중급", "고급"]
        let level = levels.first { tags.contains($0) } ?? ""
        let pos = tags.filter { !levels.contains($0) }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        let glossary: [Any] = format == 1 ? Array(row[5...]) : (row[5] as? [Any] ?? [])
        var senses = glossary.compactMap(Self.text(of:)).filter { !$0.isEmpty }
        var lemma = term
        if let first = senses.first, Hangul.isAllSyllables(first) {
            lemma = first
            senses.removeFirst()
        }
        try store.insertTerm(dict: dict, term: term, lemma: lemma, pos: pos.joined(separator: " "),
                             level: level, senses: senses, variant: lemma != term)
        return 1
    }

    private func insertMeta(_ row: [Any], dict: Int64) throws -> Int {
        guard row.count >= 3, let term = row[0] as? String, Hangul.isAllSyllables(term), let mode = row[1] as? String else { return 0 }
        switch mode {
        case "freq":
            guard let rank = Self.frequency(row[2]) else { return 0 }
            try store.insertMeta(dict: dict, term: term, kind: "freq", number: rank, text: nil)
        case "ipa":
            guard let data = row[2] as? [String: Any],
                  let transcriptions = data["transcriptions"] as? [[String: Any]],
                  let ipa = transcriptions.first?["ipa"] as? String else { return 0 }
            try store.insertMeta(dict: dict, term: term, kind: "pron", number: nil, text: ipa)
        default:
            return 0
        }
        return 1
    }

    static func frequency(_ value: Any) -> Int? {
        if let n = value as? Int { return n }
        if let n = value as? Double { return Int(n) }
        guard let object = value as? [String: Any] else { return nil }
        if let inner = object["frequency"] { return frequency(inner) }
        return frequency(object["value"] as Any)
    }

    /// Flattens a Yomichan glossary item (string, text object, or structured content) to plain text.
    static func text(of item: Any) -> String? {
        if let string = item as? String { return string.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let array = item as? [Any] { return array.compactMap(text(of:)).joined() }
        guard let object = item as? [String: Any] else { return nil }
        switch object["type"] as? String {
        case "text": return object["text"] as? String
        case "image": return nil
        default: return object["content"].flatMap(text(of:))
        }
    }

    // MARK: Files

    private func unzip(_ zip: URL, to folder: URL, name: String) throws {
        // ditto copes with file names in other encodings (Shift-JIS) where unzip gives up.
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", zip.path, folder.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { throw DictionaryError.notAZip(name) }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw DictionaryError.notAZip(name) }
    }

    private static func readArray(_ file: URL, name: String) throws -> [Any] {
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
            throw DictionaryError.brokenFile(name, file.lastPathComponent)
        }
        return rows
    }

    /// The mode ("freq", "ipa", "pitch") of the first row in a meta bank, read from its first bytes.
    private static func peekMode(_ file: URL) throws -> String? {
        guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
        defer { try? handle.close() }
        let head = String(decoding: handle.readData(ofLength: 4_096), as: UTF8.self)
        for mode in ["freq", "ipa", "pitch"] where head.contains("\"\(mode)\"") { return mode }
        return nil
    }

    /// term_bank_2.json before term_bank_10.json.
    private static func bankOrder(_ a: URL, _ b: URL) -> Bool {
        a.lastPathComponent.compare(b.lastPathComponent, options: .numeric) == .orderedAscending
    }
}
