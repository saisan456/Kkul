import Foundation
@testable import KkulKit

/// An in-memory Anki behind AnkiConnect's JSON API, served through URLProtocol,
/// so tests never need Anki. Holds decks, note types, notes, and media files.
final class FakeAnki: @unchecked Sendable {
    // @unchecked: every access goes through `lock`.
    struct Note { let id: Int; let deck: String; let model: String; var fields: [String: String]; let tags: [String] }

    fileprivate let lock = NSLock()
    fileprivate var _decks: Set<String> = ["Default"]
    private var _models: [String: [String]] = ["Basic": ["Front", "Back"]]
    private var _templates: [String: [String]] = [:]
    fileprivate var _notes: [Note] = []
    fileprivate var _media: [String: Int] = [:]
    fileprivate var _calls: [String] = []
    var version = 6
    /// False for an AnkiConnect without the review API.
    var reviewAPI = true
    fileprivate var _cards: [Card] = []
    fileprivate var _selected: String?
    fileprivate var _undo: [[Card]] = []
    fileprivate var _reviews: [String] = []
    fileprivate var _syncPolls = 0
    fileprivate var _syncs = 0
    /// Set to make the next sync fail with this message.
    var syncFailure: String?
    var reviews: [String] { lock.withLock { _reviews } }
    var isRunning = true
    var failWords: Set<String> = []

    var decks: Set<String> { lock.withLock { _decks } }
    var models: [String: [String]] { lock.withLock { _models } }
    var templates: [String: [String]] { lock.withLock { _templates } }
    var notes: [Note] { lock.withLock { _notes } }
    var media: [String: Int] { lock.withLock { _media } }
    var calls: [String] { lock.withLock { _calls } }

    func addModel(_ name: String, fields: [String]) {
        lock.withLock { _models[name] = fields }
    }

    func addNote(deck: String, model: String = "Basic", fields: [String: String]) {
        lock.withLock {
            _decks.insert(deck)
            _notes.append(Note(id: 1_000 + _notes.count, deck: deck, model: model, fields: fields, tags: []))
        }
    }

    /// A client that talks to this fake.
    func client() -> AnkiConnect {
        let id = UUID().uuidString
        FakeAnkiProtocol.register(self, id: id)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeAnkiProtocol.self]
        return AnkiConnect(url: URL(string: "http://fake-anki-\(id).test:8765")!, session: URLSession(configuration: configuration))
    }

    func handle(_ body: [String: Any]) -> Any {
        if let method = body["method"] as? String { return handleRPC(method, body["params"] as? [String: Any] ?? [:]) }
        let action = body["action"] as? String ?? ""
        let params = body["params"] as? [String: Any] ?? [:]
        lock.withLock { _calls.append(action) }
        do {
            return ["result": try perform(action, params), "error": NSNull()]
        } catch {
            return ["result": NSNull(), "error": "\(error)"]
        }
    }

    struct AnkiError: Error, CustomStringConvertible { let description: String }

    private func perform(_ action: String, _ params: [String: Any]) throws -> Any {
        try lock.withLock {
            switch action {
            case "version": return version
            case "deckNames": return Array(_decks).sorted()
            case "createDeck":
                let name = params["deck"] as! String
                _decks.insert(name)
                return 1
            case "modelNames": return Array(_models.keys).sorted()
            case "modelFieldNames":
                guard let fields = _models[params["modelName"] as! String] else { throw AnkiError(description: "model was not found") }
                return fields
            case "createModel":
                let name = params["modelName"] as! String
                guard _models[name] == nil else { throw AnkiError(description: "Model name already exists") }
                _models[name] = params["inOrderFields"] as? [String]
                _templates[name] = (params["cardTemplates"] as? [[String: String]] ?? []).compactMap { $0["Name"] }
                return [String: Any]()
            case "modelFieldAdd":
                let name = params["modelName"] as! String
                _models[name, default: []].insert(params["fieldName"] as! String, at: min(params["index"] as! Int, _models[name]!.count))
                return NSNull()
            case "updateModelTemplates", "updateModelStyling", "guiBrowse": return NSNull()
            case "findNotes":
                let query = params["query"] as! String
                // Supports deck:"Name" (with subdecks) only, which is what Kkul sends.
                let deck = query.replacingOccurrences(of: "deck:", with: "").replacingOccurrences(of: "\"", with: "")
                return _notes.filter { $0.deck == deck || $0.deck.hasPrefix(deck + "::") }.map(\.id)
            case "notesInfo":
                let ids = Set(params["notes"] as! [Int])
                return _notes.filter { ids.contains($0.id) }.map { note in
                    let order = _models[note.model] ?? Array(note.fields.keys)
                    var fields: [String: Any] = [:]
                    for (index, name) in order.enumerated() { fields[name] = ["value": note.fields[name] ?? "", "order": index] }
                    return ["noteId": note.id, "modelName": note.model, "fields": fields, "tags": note.tags] as [String: Any]
                }
            case "multi":
                let actions = params["actions"] as! [[String: Any]]
                return actions.map { item -> [String: Any] in
                    do {
                        return ["result": try addNote(item["params"] as! [String: Any]), "error": NSNull()]
                    } catch {
                        return ["result": NSNull(), "error": "\(error)"]
                    }
                }
            case "storeMediaFile":
                let name = params["filename"] as! String
                let size = (params["data"] as? String).flatMap { Data(base64Encoded: $0)?.count } ?? (params["url"] != nil ? 1 : 0)
                _media[name] = size
                return name
            default:
                throw AnkiError(description: "unsupported action")
            }
        }
    }

    /// Runs inside `lock`.
    private func addNote(_ params: [String: Any]) throws -> Int {
        let note = params["note"] as! [String: Any]
        let deck = note["deckName"] as! String
        let model = note["modelName"] as! String
        let fields = note["fields"] as! [String: String]
        guard _decks.contains(deck) else { throw AnkiError(description: "deck was not found: \(deck)") }
        guard let modelFields = _models[model] else { throw AnkiError(description: "model was not found: \(model)") }
        let first = fields[modelFields[0]] ?? ""
        if failWords.contains(first) { throw AnkiError(description: "cannot create note for unknown reason") }
        if _notes.contains(where: { $0.deck == deck && $0.model == model && $0.fields[modelFields[0]] == first }) {
            throw AnkiError(description: "cannot create note because it is a duplicate")
        }
        let id = 5_000 + _notes.count
        _notes.append(Note(id: id, deck: deck, model: model, fields: fields, tags: note["tags"] as? [String] ?? []))
        return id
    }
}

// MARK: Review API (/api/v1)

extension FakeAnki {
    /// A tiny scheduler: new cards first come as "new", Again or Hard keep a card in learning,
    /// Good or Easy send it away for today.
    struct Card { let id: String; let noteId: Int; var queue: String; var done = false }

    func handleRPC(_ method: String, _ params: [String: Any]) -> Any {
        lock.withLock { _calls.append(method) }
        do {
            return ["jsonrpc": "2.0", "id": 1, "result": try review(method, params)]
        } catch {
            return ["jsonrpc": "2.0", "id": 1, "error": ["code": 1001, "message": "\(error)"]]
        }
    }

    private func review(_ method: String, _ params: [String: Any]) throws -> Any {
        try lock.withLock {
            guard reviewAPI else { throw AnkiError(description: "Method not found") }
            if _cards.isEmpty { _cards = _notes.map { Card(id: "\(90_000 + $0.id)", noteId: $0.id, queue: "new") } }
            func inDeck(_ deck: String) -> [Card] {
                _cards.filter { card in
                    let noteDeck = _notes.first { $0.id == card.noteId }!.deck
                    return !card.done && (noteDeck == deck || noteDeck.hasPrefix(deck + "::"))
                }
            }
            func counts(_ cards: [Card]) -> (Int, Int, Int) {
                (cards.count { $0.queue == "new" }, cards.count { $0.queue == "learning" }, cards.count { $0.queue == "review" })
            }
            switch method {
            case "collection.get": return ["profile": "User 1"]
            case "decks.list": return _decks.sorted().enumerated().map { ["id": "\($0.offset + 1)", "name": $0.element, "kind": "normal"] }
            case "decks.getCounts":
                let name = (params["deck"] as! [String: Any])["name"] as! String
                let (n, l, r) = counts(inDeck(name))
                return ["deckId": "1", "new": n, "learning": l, "review": r, "total": n + l + r]
            case "application.navigate":
                _selected = (params["deck"] as? [String: Any])?["name"] as? String
                return NSNull()
            case "scheduling.getQueue":
                let cards = inDeck(_selected ?? "Default")
                let (n, l, r) = counts(cards)
                // Learning cards come before new ones, as in Anki.
                let ordered = cards.filter { $0.queue != "new" } + cards.filter { $0.queue == "new" }
                return ["cards": ordered.prefix(params["fetchLimit"] as? Int ?? 1).map { ["cardId": $0.id, "queue": $0.queue] },
                        "newCount": n, "learningCount": l, "reviewCount": r]
            case "cards.render":
                let card = try find(params["id"] as! String)
                let note = _notes.first { $0.id == card.noteId }!
                let values = (_models[note.model] ?? []).map { note.fields[$0] ?? "" }
                let front = values.first ?? ""
                return ["cardId": card.id, "questionHtml": front, "answerHtml": front + "<hr id=answer>" + values.dropFirst().joined(separator: " "),
                        "css": ".card { color: black; }"]
            case "cards.get":
                let card = try find(params["id"] as! String)
                let note = _notes.first { $0.id == card.noteId }!
                return ["id": card.id, "noteId": "\(note.id)", "deck": ["id": "1", "name": note.deck]]
            case "notes.get":
                guard let note = _notes.first(where: { "\($0.id)" == params["id"] as? String }) else { throw AnkiError(description: "Note not found") }
                return ["id": "\(note.id)", "noteType": ["id": "1", "name": note.model], "fields": note.fields]
            case "scheduling.predict":
                let card = try find(params["cardId"] as! String)
                return ["cardId": card.id, "source": "scheduler", "stateToken": "t-\(card.id)-\(card.queue)-\(_syncs)",
                        "answers": [("again", "<1m"), ("hard", "<6m"), ("good", "<10m"), ("easy", "4d")]
                            .map { ["rating": $0.0, "label": "\u{2068}\($0.1)\u{2069}", "interval": NSNull()] }]
            case "scheduling.answer":
                let id = params["cardId"] as! String
                let card = try find(id)
                guard params["stateToken"] as? String == "t-\(card.id)-\(card.queue)-\(_syncs)" else { throw AnkiError(description: "Prediction/conversion token is stale.") }
                _undo.append(_cards)
                let index = _cards.firstIndex { $0.id == id }!
                switch params["rating"] as! String {
                case "again", "hard": _cards[index].queue = "learning"
                default: _cards[index].done = true
                }
                _reviews.append(params["rating"] as! String)
                return ["cardId": id, "reviewId": "\(_reviews.count)", "scheduling": [String: Any]()]
            case "collection.undo":
                guard let last = _undo.popLast() else { throw AnkiError(description: "Nothing to undo") }
                _cards = last
                _reviews.removeLast()
                return ["operationId": "op1", "method": "collection.undo", "session": NSNull()]
            case "collection.sync":
                // A sync reopens the collection: every earlier answer token is stale, as in the add-on.
                _syncs += 1
                _syncPolls = 0
                return ["operationId": "sync1", "method": "collection.sync", "session": NSNull()]
            case "operations.get":
                guard params["operationId"] as? String == "sync1" else { return ["operationId": "op1", "state": "succeeded"] }
                _syncPolls += 1
                if let failure = syncFailure { return ["operationId": "sync1", "state": "failed", "error": ["code": 1011, "message": failure]] }
                return ["operationId": "sync1", "state": _syncPolls < 2 ? "running" : "succeeded"]
            case "media.get":
                guard let size = _media[params["filename"] as! String] else { throw AnkiError(description: "Media not found") }
                return ["filename": params["filename"]!, "data": Data(repeating: 1, count: size).base64EncodedString()]
            default: throw AnkiError(description: "Method not found")
            }
        }
    }

    /// Runs inside `lock`.
    private func find(_ id: String) throws -> Card {
        guard let card = _cards.first(where: { $0.id == id }) else { throw AnkiError(description: "Card not found") }
        return card
    }

    /// A review client that talks to this fake.
    func reviewClient() -> AnkiReview {
        let anki = client()
        return AnkiReview(url: anki.url, session: anki.session)
    }
}

final class FakeAnkiProtocol: URLProtocol {
    nonisolated(unsafe) private static var fakes: [String: FakeAnki] = [:] // guarded by lock
    private static let lock = NSLock()

    static func register(_ fake: FakeAnki, id: String) {
        lock.withLock { fakes[id] = fake }
    }

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host?.hasPrefix("fake-anki-") == true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let id = String(request.url!.host!.dropFirst("fake-anki-".count).dropLast(".test".count))
        guard let fake = Self.lock.withLock({ Self.fakes[id] }), fake.isRunning else {
            client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
            return
        }
        let body = request.httpBody ?? request.httpBodyStream.map(Self.read) ?? Data()
        let json = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] ?? [:]
        let data = try! JSONSerialization.data(withJSONObject: fake.handle(json))
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!,
                            cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func read(_ stream: InputStream) -> Data {
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count <= 0 { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
