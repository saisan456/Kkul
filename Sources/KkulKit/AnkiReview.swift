import Foundation

/// Studies Anki decks through AnkiConnect's JSON-RPC API (`/api/v1`), with Anki's own scheduler.
/// Kkul keeps no due dates: every answer goes to Anki and lands in its review log.
public struct AnkiReview: Sendable {
    public typealias Failure = AnkiConnect.Failure

    public enum Rating: String, Codable, Sendable, CaseIterable {
        case again, hard, good, easy

        /// The number key that gives this rating, 1–4, as in Anki.
        public var key: Int { Self.allCases.firstIndex(of: self)! + 1 }
        public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    }

    public struct DeckCounts: Codable, Equatable, Sendable {
        public var new: Int
        public var learning: Int
        public var review: Int
        public init(new: Int, learning: Int, review: Int) {
            self.new = new; self.learning = learning; self.review = review
        }
        public var due: Int { new + learning + review }
    }

    public struct QueuedCard: Codable, Equatable, Sendable {
        public let cardId: String
        public let queue: String
    }

    public struct Queue: Codable, Equatable, Sendable {
        public let cards: [QueuedCard]
        public let newCount: Int
        public let learningCount: Int
        public let reviewCount: Int
        public var counts: DeckCounts { DeckCounts(new: newCount, learning: learningCount, review: reviewCount) }
    }

    public struct Rendered: Codable, Equatable, Sendable {
        public let questionHtml: String
        public let answerHtml: String
        public let css: String
        public init(questionHtml: String, answerHtml: String, css: String) {
            self.questionHtml = questionHtml; self.answerHtml = answerHtml; self.css = css
        }
    }

    public struct Answer: Codable, Equatable, Sendable {
        public let rating: Rating
        public let label: String
        /// The interval shown on the button, without Anki's direction marks.
        public var interval: String { AnkiReview.cleanLabel(label) }
    }

    public struct Prediction: Codable, Equatable, Sendable {
        public let stateToken: String
        public let answers: [Answer]
    }

    public struct CardInfo: Codable, Equatable, Sendable {
        public struct Summary: Codable, Equatable, Sendable { public let id: String; public let name: String }
        public let id: String
        public let noteId: String
        public let deck: Summary
    }

    public struct Note: Codable, Equatable, Sendable {
        public let id: String
        public let noteType: CardInfo.Summary
        public let fields: [String: String]
    }

    public struct Deck: Codable, Equatable, Sendable {
        public let id: String
        public let name: String
        public let kind: String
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

    // MARK: Decks

    /// True when the add-on speaks the `/api/v1` review API (AnkiConnect 2025 and later).
    public func isAvailable() async -> Bool {
        let result: AnyJSON? = try? await rpc("collection.get")
        return result != nil
    }

    public func decks() async throws -> [Deck] {
        try await rpc("decks.list")
    }

    public func counts(deck: String) async throws -> DeckCounts {
        try await rpc("decks.getCounts", ["deck": ["name": deck], "includeChildren": true])
    }

    /// Selects `deck` in Anki, so the queue comes from it. Anki stays in the background.
    public func select(deck: String) async throws {
        let _: AnyJSON = try await rpc("application.navigate", ["view": "deckOverview", "deck": ["name": deck]])
    }

    // MARK: Studying

    /// The next cards of the selected deck, in Anki's order, with what is left today.
    public func queue(limit: Int = 1) async throws -> Queue {
        try await rpc("scheduling.getQueue", ["fetchLimit": limit])
    }

    public func render(card: String) async throws -> Rendered {
        try await rpc("cards.render", ["id": card])
    }

    public func card(_ id: String) async throws -> CardInfo {
        try await rpc("cards.get", ["id": id])
    }

    public func note(_ id: String) async throws -> Note {
        try await rpc("notes.get", ["id": id])
    }

    public func predict(card: String) async throws -> Prediction {
        try await rpc("scheduling.predict", ["cardId": card])
    }

    public func answer(card: String, rating: Rating, token: String, elapsedMs: Int) async throws {
        let _: AnyJSON = try await rpc("scheduling.answer", [
            "cardId": card, "rating": rating.rawValue, "stateToken": token, "elapsedMs": max(0, elapsedMs),
        ])
    }

    /// Undoes Anki's last change (the last answer while studying) and waits until it is done.
    public func undo() async throws {
        struct Started: Decodable { let operationId: String }
        struct Operation: Decodable { let state: String }
        let started: Started = try await rpc("collection.undo")
        for _ in 0..<40 {
            let operation: Operation = try await rpc("operations.get", ["operationId": started.operationId])
            switch operation.state {
            case "succeeded": return
            case "failed", "cancelled": throw Failure.anki("Anki couldn't undo.")
            default: try await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    // MARK: Sync

    /// Where a sync with AnkiWeb stands.
    public enum SyncState: Equatable, Sendable {
        case running
        /// Anki asks which side wins a full sync, in its own window.
        case waitingForUser
        case done
        case failed(String)
    }

    /// Starts Anki's own sync with AnkiWeb (the same as its Sync button) and returns its id.
    public func startSync() async throws -> String {
        struct Started: Decodable { let operationId: String }
        let started: Started = try await rpc("collection.sync", ["includeMedia": true])
        return started.operationId
    }

    /// How the sync `id` is going.
    public func syncState(_ id: String) async throws -> SyncState {
        struct Operation: Decodable {
            struct Problem: Decodable { let message: String }
            let state: String
            let error: Problem?
        }
        let operation: Operation = try await rpc("operations.get", ["operationId": id])
        switch operation.state {
        case "succeeded": return .done
        case "waitingForUser": return .waitingForUser
        case "failed", "cancelled": return .failed(operation.error?.message ?? "Anki couldn't sync.")
        default: return .running
        }
    }

    /// The bytes of a media file in Anki's collection, such as a card's audio.
    public func media(_ filename: String) async throws -> Data {
        struct File: Decodable { let data: String }
        let file: File = try await rpc("media.get", ["filename": filename])
        guard let data = Data(base64Encoded: file.data) else { throw Failure.badResponse }
        return data
    }

    // MARK: Text

    /// Anki wraps intervals in Unicode isolates (U+2068 … U+2069); a button shows the plain text.
    public static func cleanLabel(_ label: String) -> String {
        String(label.unicodeScalars.filter { $0 != "\u{2068}" && $0 != "\u{2069}" }).trimmingCharacters(in: .whitespaces)
    }

    /// The `[sound:file]` names in a field's text, in order.
    public static func soundFiles(in text: String) -> [String] {
        text.matches(of: /\[sound:([^\]]+)\]/).map { String($0.output.1) }
    }

    // MARK: Transport

    func rpc<T: Decodable>(_ method: String, _ params: [String: Any] = [:]) async throws -> T {
        var request = URLRequest(url: url.appending(path: "api/v1"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "jsonrpc": "2.0", "id": 1, "method": method, "params": params,
        ] as [String: Any])
        let data: Data
        do {
            (data, _) = try await session.data(for: request)
        } catch {
            throw Failure.notReachable
        }
        guard let envelope = try? JSONDecoder().decode(Envelope<T>.self, from: data) else { throw Failure.badResponse }
        if let error = envelope.error { throw Failure.anki(error.message) }
        if let result = envelope.result { return result }
        if let none = AnyJSON() as? T { return none }
        throw Failure.badResponse
    }

    struct Envelope<T: Decodable>: Decodable {
        struct RPCError: Decodable { let message: String }
        let result: T?
        let error: RPCError?
    }

    /// Any JSON value, for results Kkul doesn't read.
    struct AnyJSON: Decodable {
        init() {}
        init(from decoder: Decoder) throws {}
    }
}
