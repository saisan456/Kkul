import Foundation
import SQLite3

/// An imported dictionary, as the Dictionaries page lists it.
public struct DictionaryInfo: Identifiable, Hashable, Sendable {
    public enum Kind: String, Sendable, CaseIterable {
        case translations, frequency, pronunciation
        public var title: String {
            switch self {
            case .translations: "Translations"
            case .frequency: "Frequency"
            case .pronunciation: "Pronunciation"
            }
        }
    }
    public let id: Int64
    public var title: String
    public var revision: String
    public var kind: Kind
    public var isEnabled: Bool
    public var priority: Int
    public var entryCount: Int
    /// The language of the translations: "en", "ja", "ko", or "" when unknown.
    public var language: String = ""

    public var languageName: String? {
        switch language {
        case "en": "English"
        case "ja": "Japanese"
        case "ko": "Korean"
        default: nil
        }
    }
}

/// One dictionary entry for a headword.
public struct TermEntry: Hashable, Sendable {
    public let dictionaryID: Int64
    /// The headword as written in the dictionary.
    public let term: String
    /// The dictionary form it belongs to. Same as `term` except for KRDICT's
    /// conjugated-form entries (새삼스러울 → 새삼스럽다).
    public let lemma: String
    public let partOfSpeech: String
    /// "초급", "중급", "고급", or "".
    public let level: String
    public let senses: [String]
    public let isFormOfOtherWord: Bool
    /// The dictionary's translation language ("en", "ja", "ko", or "").
    public var language: String = ""
}

public enum DictionaryError: LocalizedError, Equatable {
    case database(String)
    case notAZip(String)
    case notYomichan(String)
    case brokenFile(String, String)
    case alreadyImported(String)
    case empty(String)
    case bundleWithoutKorean(String, [String])

    public var errorDescription: String? {
        switch self {
        case .database(let message): "The dictionary database failed: \(message)"
        case .notAZip(let name): "\(name) isn't a zip file."
        case .notYomichan(let name): "\(name) isn't a Yomichan dictionary."
        case .brokenFile(let name, let file): "\(name) has a broken file: \(file)."
        case .alreadyImported(let title): "\(title) is already imported."
        case .empty(let name): "\(name) has no Korean words in it."
        case .bundleWithoutKorean(let name, let titles):
            "\(name) holds \(titles.count) other dictionaries (\(titles.prefix(3).joined(separator: ", "))\(titles.count > 3 ? "…" : "")), but none has Korean words."
        }
    }
}

/// All imported dictionaries, in one SQLite file. Not thread-safe: give each
/// task its own instance (SQLite's WAL mode lets them read while one writes).
public final class DictionaryStore {
    let db: OpaquePointer
    private var statements: [String: OpaquePointer] = [:]
    private var entryCache: [String: [TermEntry]] = [:]

    public init(url: URL) throws {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var handle: OpaquePointer?
        guard sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK,
              let handle else {
            throw DictionaryError.database("could not open \(url.lastPathComponent)")
        }
        db = handle
        // An import holds the write lock for several seconds; readers wait rather than fail.
        sqlite3_busy_timeout(db, 120_000)
        try execute("""
            PRAGMA journal_mode = WAL;
            CREATE TABLE IF NOT EXISTS dictionaries(
                id INTEGER PRIMARY KEY, title TEXT NOT NULL, revision TEXT NOT NULL, kind TEXT NOT NULL,
                enabled INTEGER NOT NULL DEFAULT 1, priority INTEGER NOT NULL DEFAULT 0,
                count INTEGER NOT NULL DEFAULT 0, complete INTEGER NOT NULL DEFAULT 0);
            CREATE TABLE IF NOT EXISTS terms(
                dict INTEGER NOT NULL, jamo TEXT NOT NULL, term TEXT NOT NULL, lemma TEXT NOT NULL,
                pos TEXT NOT NULL, level TEXT NOT NULL, senses TEXT NOT NULL, variant INTEGER NOT NULL);
            CREATE INDEX IF NOT EXISTS terms_jamo ON terms(jamo);
            CREATE INDEX IF NOT EXISTS terms_lemma ON terms(lemma);
            CREATE TABLE IF NOT EXISTS meta(
                dict INTEGER NOT NULL, term TEXT NOT NULL, kind TEXT NOT NULL, number INTEGER, text TEXT);
            CREATE INDEX IF NOT EXISTS meta_term ON meta(term, kind);
            """)
        // Added after the first release: the translation language of each dictionary.
        if sqlite3_exec(db, "SELECT language FROM dictionaries LIMIT 0", nil, nil, nil) != SQLITE_OK {
            try execute("ALTER TABLE dictionaries ADD COLUMN language TEXT NOT NULL DEFAULT ''")
        }
        for id in try ids(where: "complete = 1 AND kind = 'translations' AND language = ''") {
            try run("UPDATE dictionaries SET language = ? WHERE id = ?", [try detectLanguage(of: id), id])
        }
        // A crash or Cancel can leave a half-imported dictionary behind.
        for id in try ids(where: "complete = 0") { try deleteRows(of: id) }
    }

    deinit {
        for statement in statements.values { sqlite3_finalize(statement) }
        sqlite3_close(db)
    }

    // MARK: Dictionaries

    public func dictionaries() throws -> [DictionaryInfo] {
        let s = try prepare("SELECT id, title, revision, kind, enabled, priority, count, language FROM dictionaries WHERE complete = 1 ORDER BY priority, id")
        var list: [DictionaryInfo] = []
        while sqlite3_step(s) == SQLITE_ROW {
            list.append(DictionaryInfo(
                id: sqlite3_column_int64(s, 0), title: text(s, 1), revision: text(s, 2),
                kind: DictionaryInfo.Kind(rawValue: text(s, 3)) ?? .translations,
                isEnabled: sqlite3_column_int(s, 4) != 0, priority: Int(sqlite3_column_int(s, 5)),
                entryCount: Int(sqlite3_column_int(s, 6)), language: text(s, 7)))
        }
        sqlite3_reset(s)
        return list
    }

    public func setEnabled(_ enabled: Bool, id: Int64) throws {
        try run("UPDATE dictionaries SET enabled = ? WHERE id = ?", [enabled ? 1 : 0, id])
        clearCaches()
    }

    public func setOrder(_ ids: [Int64]) throws {
        try execute("BEGIN")
        for (index, id) in ids.enumerated() { try run("UPDATE dictionaries SET priority = ? WHERE id = ?", [index, id]) }
        try execute("COMMIT")
        clearCaches()
    }

    public func remove(id: Int64) throws {
        try execute("BEGIN")
        try deleteRows(of: id)
        try execute("COMMIT")
        clearCaches()
    }

    // MARK: Lookup

    /// Entries whose headword is this jamo string, from enabled dictionaries,
    /// in dictionary order.
    public func entries(jamo: String) throws -> [TermEntry] {
        if let cached = entryCache[jamo] { return cached }
        let s = try prepare("""
            SELECT t.dict, t.term, t.lemma, t.pos, t.level, t.senses, t.variant, d.language FROM terms t
            JOIN dictionaries d ON d.id = t.dict WHERE t.jamo = ? AND d.enabled = 1 AND d.complete = 1
            ORDER BY d.priority, d.id
            """)
        bind(s, 1, jamo)
        var list: [TermEntry] = []
        while sqlite3_step(s) == SQLITE_ROW { list.append(entry(s)) }
        sqlite3_reset(s)
        entryCache[jamo] = list
        return list
    }

    /// The real (not conjugated-form) entries for a dictionary form.
    public func entries(lemma: String) throws -> [TermEntry] {
        try entries(jamo: Hangul.disassemble(lemma)).filter { !$0.isFormOfOtherWord && $0.term == lemma }
    }

    /// Frequency rank from the first enabled frequency dictionary that has it. Lower is more common.
    public func frequencyRank(_ term: String) throws -> Int? {
        let s = try prepare("""
            SELECT m.number FROM meta m JOIN dictionaries d ON d.id = m.dict
            WHERE m.term = ? AND m.kind = 'freq' AND d.enabled = 1 AND d.complete = 1 ORDER BY d.priority, d.id LIMIT 1
            """)
        bind(s, 1, term)
        defer { sqlite3_reset(s) }
        return sqlite3_step(s) == SQLITE_ROW ? Int(sqlite3_column_int64(s, 0)) : nil
    }

    /// Pronunciation (as written by the dictionary) for a term.
    public func pronunciation(_ term: String) throws -> String? {
        let s = try prepare("""
            SELECT m.text FROM meta m JOIN dictionaries d ON d.id = m.dict
            WHERE m.term = ? AND m.kind = 'pron' AND d.enabled = 1 AND d.complete = 1 ORDER BY d.priority, d.id LIMIT 1
            """)
        bind(s, 1, term)
        defer { sqlite3_reset(s) }
        return sqlite3_step(s) == SQLITE_ROW ? text(s, 0) : nil
    }

    /// Forgets cached lookups after another connection changed the dictionaries.
    public func clearCachesForReload() {
        clearCaches()
    }

    func clearCaches() {
        entryCache.removeAll()
    }

    /// Adds a small dictionary from code (seed data, tests). Terms are (headword, part of speech, level, senses).
    @discardableResult
    public func addDictionary(title: String, revision: String, kind: DictionaryInfo.Kind,
                              terms: [(String, String, String, [String])] = [], ranks: [String: Int] = [:],
                              entryCount: Int? = nil) throws -> Int64 {
        let id = try beginDictionary(title: title, revision: revision, kind: kind)
        for (term, pos, level, senses) in terms {
            try insertTerm(dict: id, term: term, lemma: term, pos: pos, level: level, senses: senses, variant: false)
        }
        for (term, rank) in ranks { try insertMeta(dict: id, term: term, kind: "freq", number: rank, text: nil) }
        try finishDictionary(id, count: entryCount ?? (terms.count + ranks.count))
        return id
    }

    // MARK: Writing (used by YomichanImporter)

    func beginDictionary(title: String, revision: String, kind: DictionaryInfo.Kind) throws -> Int64 {
        let existing = try prepare("SELECT 1 FROM dictionaries WHERE title = ? AND revision = ? AND complete = 1")
        bind(existing, 1, title)
        bind(existing, 2, revision)
        let duplicate = sqlite3_step(existing) == SQLITE_ROW
        sqlite3_reset(existing)
        if duplicate { throw DictionaryError.alreadyImported(title) }
        try execute("BEGIN")
        try run("INSERT INTO dictionaries(title, revision, kind, priority) VALUES (?, ?, ?, (SELECT IFNULL(MAX(priority), -1) + 1 FROM dictionaries))",
                [title, revision, kind.rawValue])
        return sqlite3_last_insert_rowid(db)
    }

    func insertTerm(dict: Int64, term: String, lemma: String, pos: String, level: String, senses: [String], variant: Bool) throws {
        let s = try prepare("INSERT INTO terms(dict, jamo, term, lemma, pos, level, senses, variant) VALUES (?, ?, ?, ?, ?, ?, ?, ?)")
        try step(s, [dict, Hangul.disassemble(term), term, lemma, pos, level, senses.joined(separator: "\n"), variant ? 1 : 0])
    }

    func insertMeta(dict: Int64, term: String, kind: String, number: Int?, text: String?) throws {
        let s = try prepare("INSERT INTO meta(dict, term, kind, number, text) VALUES (?, ?, ?, ?, ?)")
        try step(s, [dict, term, kind, number.map { Int64($0) } as Any, text as Any])
    }

    func finishDictionary(_ id: Int64, count: Int) throws {
        let language = try detectLanguage(of: id)
        try run("UPDATE dictionaries SET complete = 1, count = ?, language = ? WHERE id = ?", [count, language, id])
        try execute("COMMIT")
        clearCaches()
    }

    func abandonDictionary() {
        sqlite3_exec(db, "ROLLBACK", nil, nil, nil)
    }

    /// Guesses the translation language from a sample of senses: kana means Japanese,
    /// mostly Latin letters means English, mostly Hangul means Korean.
    private func detectLanguage(of id: Int64) throws -> String {
        let s = try prepare("SELECT senses FROM terms WHERE dict = ? AND senses != '' LIMIT 400")
        sqlite3_bind_int64(s, 1, id)
        var kana = 0, latin = 0, hangul = 0
        while sqlite3_step(s) == SQLITE_ROW {
            for scalar in text(s, 0).unicodeScalars {
                switch scalar.value {
                case 0x3040...0x30FF: kana += 1
                case 0x41...0x5A, 0x61...0x7A: latin += 1
                case 0xAC00...0xD7A3: hangul += 1
                default: break
                }
            }
        }
        sqlite3_reset(s)
        if kana > 0, kana * 20 > latin { return "ja" }
        if latin > hangul { return "en" }
        return hangul > 0 ? "ko" : ""
    }

    // MARK: SQLite plumbing

    private func ids(where condition: String) throws -> [Int64] {
        let s = try prepare("SELECT id FROM dictionaries WHERE \(condition)")
        var list: [Int64] = []
        while sqlite3_step(s) == SQLITE_ROW { list.append(sqlite3_column_int64(s, 0)) }
        sqlite3_reset(s)
        return list
    }

    private func deleteRows(of id: Int64) throws {
        try run("DELETE FROM terms WHERE dict = ?", [id])
        try run("DELETE FROM meta WHERE dict = ?", [id])
        try run("DELETE FROM dictionaries WHERE id = ?", [id])
    }

    private func entry(_ s: OpaquePointer) -> TermEntry {
        let senses = text(s, 5)
        return TermEntry(dictionaryID: sqlite3_column_int64(s, 0), term: text(s, 1), lemma: text(s, 2),
                         partOfSpeech: text(s, 3), level: text(s, 4),
                         senses: senses.isEmpty ? [] : senses.components(separatedBy: "\n"),
                         isFormOfOtherWord: sqlite3_column_int(s, 6) != 0, language: text(s, 7))
    }

    func execute(_ sql: String) throws {
        var message: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &message) != SQLITE_OK {
            let text = message.map { String(cString: $0) } ?? "unknown error"
            sqlite3_free(message)
            throw DictionaryError.database(text)
        }
    }

    private func run(_ sql: String, _ values: [Any]) throws {
        try step(try prepare(sql), values)
    }

    private func step(_ s: OpaquePointer, _ values: [Any]) throws {
        for (index, value) in values.enumerated() {
            let i = Int32(index + 1)
            switch value {
            case let v as String: bind(s, i, v)
            case let v as Int: sqlite3_bind_int64(s, i, Int64(v))
            case let v as Int64: sqlite3_bind_int64(s, i, v)
            default: sqlite3_bind_null(s, i)
            }
        }
        let result = sqlite3_step(s)
        sqlite3_reset(s)
        sqlite3_clear_bindings(s)
        guard result == SQLITE_DONE || result == SQLITE_ROW else {
            throw DictionaryError.database(String(cString: sqlite3_errmsg(db)))
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        if let cached = statements[sql] { return cached }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw DictionaryError.database(String(cString: sqlite3_errmsg(db)))
        }
        statements[sql] = statement
        return statement
    }

    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private func bind(_ s: OpaquePointer, _ index: Int32, _ value: String) {
        sqlite3_bind_text(s, index, value, -1, Self.transient)
    }

    private func text(_ s: OpaquePointer, _ column: Int32) -> String {
        sqlite3_column_text(s, column).map { String(cString: $0) } ?? ""
    }
}
