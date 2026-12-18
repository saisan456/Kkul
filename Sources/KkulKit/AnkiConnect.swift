import Foundation

/// Talks to Anki through the AnkiConnect add-on (https://foosoft.net/projects/anki-connect/).
public struct AnkiConnect: Sendable {
    public static let defaultURL = URL(string: "http://127.0.0.1:8765")!
    public static let addOnCode = "2055492159"
    public static let minimumVersion = 6

    public enum Status: Equatable, Sendable {
        case connected(version: Int)
        /// Nothing answers at the address.
        case ankiNotOpen
        /// Something answered, but not a usable AnkiConnect.
        case addOnMissing
    }

    public enum Failure: LocalizedError, Equatable {
        case notReachable
        case badResponse
        case anki(String)

        public var errorDescription: String? {
            switch self {
            case .notReachable: "Anki isn't open."
            case .badResponse: "AnkiConnect isn't installed, or didn't answer."
            case .anki(let message): message.prefix(1).uppercased() + message.dropFirst()
            }
        }
    }

    public let url: URL
    let session: URLSession

    public init(url: URL = AnkiConnect.defaultURL, session: URLSession? = nil) {
        self.url = url
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 10
            self.session = URLSession(configuration: configuration)
        }
    }

    // MARK: Status

    public func status() async -> Status {
        do {
            let version: Int = try await invoke("version")
            return version >= Self.minimumVersion ? .connected(version: version) : .addOnMissing
        } catch Failure.notReachable {
            return .ankiNotOpen
        } catch {
            return .addOnMissing
        }
    }

    // MARK: Actions

    public func deckNames() async throws -> [String] {
        try await invoke("deckNames")
    }

    public func createDeck(_ name: String) async throws {
        let _: Int = try await invoke("createDeck", ["deck": name])
    }

    public func findNotes(_ query: String) async throws -> [Int] {
        try await invoke("findNotes", ["query": query])
    }

    public struct NoteInfo: Decodable, Sendable {
        public struct Field: Decodable, Sendable {
            public let value: String
            public let order: Int
        }
        public let noteId: Int
        public let modelName: String
        public let fields: [String: Field]
    }

    public func notesInfo(_ ids: [Int]) async throws -> [NoteInfo] {
        try await invoke("notesInfo", ["notes": ids])
    }

    public func modelNames() async throws -> [String] {
        try await invoke("modelNames")
    }

    public func modelFieldNames(_ model: String) async throws -> [String] {
        try await invoke("modelFieldNames", ["modelName": model])
    }

    public struct CardTemplate: Sendable {
        public let name: String
        public let front: String
        public let back: String
        public init(name: String, front: String, back: String) {
            self.name = name
            self.front = front
            self.back = back
        }
    }

    public func createModel(name: String, fields: [String], css: String, templates: [CardTemplate]) async throws {
        let _: AnyDecodable = try await invoke("createModel", [
            "modelName": name, "inOrderFields": fields, "css": css, "isCloze": false,
            "cardTemplates": templates.map { ["Name": $0.name, "Front": $0.front, "Back": $0.back] },
        ])
    }

    public func addField(model: String, field: String, index: Int) async throws {
        let _: AnyDecodable = try await invoke("modelFieldAdd", ["modelName": model, "fieldName": field, "index": index])
    }

    /// Renames a field; Anki keeps its contents and updates the templates that use it.
    public func renameField(model: String, from old: String, to new: String) async throws {
        let _: AnyDecodable = try await invoke("modelFieldRename", ["modelName": model, "oldFieldName": old, "newFieldName": new])
    }

    public func updateTemplates(model: String, templates: [CardTemplate]) async throws {
        var map: [String: [String: String]] = [:]
        for template in templates { map[template.name] = ["Front": template.front, "Back": template.back] }
        let _: AnyDecodable = try await invoke("updateModelTemplates", ["model": ["name": model, "templates": map]])
    }

    public func updateStyling(model: String, css: String) async throws {
        let _: AnyDecodable = try await invoke("updateModelStyling", ["model": ["name": model, "css": css]])
    }

    public struct NewNote: Sendable {
        public let deck: String
        public let model: String
        public let fields: [String: String]
        public let tags: [String]
        public init(deck: String, model: String, fields: [String: String], tags: [String]) {
            self.deck = deck
            self.model = model
            self.fields = fields
            self.tags = tags
        }
    }

    /// Adds notes one by one in a single request (`multi`), so one failure doesn't stop the others.
    /// Returns, per note, its new id or the reason it failed.
    public func addNotes(_ notes: [NewNote]) async throws -> [Result<Int, Failure>] {
        let actions: [[String: Any]] = notes.map { note in
            ["action": "addNote", "params": ["note": [
                "deckName": note.deck, "modelName": note.model, "fields": note.fields, "tags": note.tags,
                "options": ["allowDuplicate": false, "duplicateScope": "deck"],
            ]]]
        }
        let results: [MultiResult] = try await invoke("multi", ["actions": actions])
        return results.map { item in
            if let error = item.error { return .failure(.anki(error)) }
            if let id = item.result { return .success(id) }
            return .failure(.badResponse)
        }
    }

    /// Stores a file in Anki's media folder and returns the name Anki saved it under.
    @discardableResult
    public func storeMediaFile(name: String, data: Data) async throws -> String {
        try await invoke("storeMediaFile", ["filename": name, "data": data.base64EncodedString()])
    }

    @discardableResult
    public func storeMediaFile(name: String, downloadFrom url: URL) async throws -> String {
        try await invoke("storeMediaFile", ["filename": name, "url": url.absoluteString])
    }

    /// Deletes notes and their cards (and their review history) from Anki.
    public func deleteNotes(_ ids: [Int]) async throws {
        guard !ids.isEmpty else { return }
        let _: AnyDecodable = try await invoke("deleteNotes", ["notes": ids])
    }

    /// Opens Anki's Browse window with a search.
    public func browse(_ query: String) async throws {
        let _: AnyDecodable = try await invoke("guiBrowse", ["query": query])
    }

    // MARK: Plumbing

    struct MultiResult: Decodable {
        let result: Int?
        let error: String?
    }

    struct Envelope<T: Decodable>: Decodable {
        let result: T?
        let error: String?
    }

    /// Accepts any JSON value, for actions whose result Kkul ignores.
    struct AnyDecodable: Decodable {
        init(from decoder: Decoder) throws {}
    }

    func invoke<T: Decodable>(_ action: String, _ params: [String: Any] = [:]) async throws -> T {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var body: [String: Any] = ["action": action, "version": Self.minimumVersion]
        if !params.isEmpty { body["params"] = params }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data: Data
        do {
            (data, _) = try await session.data(for: request)
        } catch let error as URLError where [.cannotConnectToHost, .cannotFindHost, .timedOut, .networkConnectionLost,
                                              .notConnectedToInternet, .cannotLoadFromNetwork].contains(error.code) {
            throw Failure.notReachable
        } catch {
            throw Failure.notReachable
        }
        // AnkiConnect wraps "multi" results too: each item is {result, error}.
        guard let envelope = try? JSONDecoder().decode(Envelope<T>.self, from: data) else { throw Failure.badResponse }
        if let error = envelope.error { throw Failure.anki(error) }
        if let result = envelope.result { return result }
        if T.self == AnyDecodable.self, let none = AnyDecodable?.none as? T { return none }
        if let decoded = try? JSONDecoder().decode(T.self, from: Data("null".utf8)) { return decoded }
        throw Failure.badResponse
    }
}

extension AnkiConnect {
    /// Search text for Anki: quotes the term and escapes Anki's special characters.
    public static func quoted(_ text: String) -> String {
        var escaped = ""
        for ch in text {
            if "\\\"*_:".contains(ch) { escaped.append("\\") }
            escaped.append(ch)
        }
        return "\"\(escaped)\""
    }

    /// Fields that hold the word itself in most Korean note types, by name.
    static let wordFieldNames = ["korean", "word", "vocab", "front", "expression", "term", "hangul", "hangeul", "한국어", "단어"]

    /// Every Hangul word written in the word fields of the notes in `deck` and its subdecks:
    /// the first field of each note, plus any field whose name says it holds the word.
    /// HTML, [sound:] tags, and punctuation are ignored, so <b>먹다</b> counts as 먹다.
    public func deckWords(inDeck deck: String) async throws -> Set<String> {
        let ids = try await findNotes("deck:\(Self.quoted(deck))")
        var words: Set<String> = []
        for start in stride(from: 0, to: ids.count, by: 500) {
            for note in try await notesInfo(Array(ids[start..<min(start + 500, ids.count)])) {
                for (name, field) in note.fields {
                    let lower = name.lowercased()
                    guard field.order == 0 || Self.wordFieldNames.contains(where: { lower.contains($0) }) else { continue }
                    words.formUnion(Self.hangulWords(in: field.value))
                }
            }
        }
        return words
    }

    /// Hangul words in a field, without HTML, sound tags, or entities.
    public static func hangulWords(in field: String) -> [String] {
        let plain = field
            .replacingOccurrences(of: "\\[sound:[^\\]]*\\]", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]*>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&[a-zA-Z#0-9]+;", with: " ", options: .regularExpression)
            .precomposedStringWithCanonicalMapping
        return WordFinder.chunks(in: plain)
    }
}
