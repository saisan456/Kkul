import Foundation

/// Finds a picture for a word on Pixabay (https://pixabay.com/api/docs/), searching its short translation.
public struct PictureFinder: Sendable {
    public static let defaultURL = URL(string: "https://pixabay.com/api/")!
    public static let signUpURL = URL(string: "https://pixabay.com/api/docs/#api_search_images")!

    public let key: String
    let baseURL: URL
    let session: URLSession

    public init(key: String, baseURL: URL = PictureFinder.defaultURL, session: URLSession = .shared) {
        self.key = key
        self.baseURL = baseURL
        self.session = session
    }

    public enum Failure: LocalizedError, Equatable {
        case badKey, offline, badResponse
        public var errorDescription: String? {
            switch self {
            case .badKey: "Pixabay didn't accept the API key. Check it in Settings > Cards."
            case .offline: "Pixabay couldn't be reached. Check the internet connection."
            case .badResponse: "Pixabay sent something Kkul didn't understand."
            }
        }
    }

    /// What to search for a short translation, or nil when a picture wouldn't help
    /// (grammar descriptions like "A bound noun used to…").
    public static func query(for shortTranslation: String) -> String? {
        var text = shortTranslation.replacingOccurrences(of: "…", with: "").lowercased()
        if text.hasPrefix("a ") && (text.contains(" used") || text.contains("noun") || text.contains("ending") || text.contains("particle")) {
            return nil
        }
        for prefix in ["to be ", "be ", "to ", "a ", "an ", "the "] where text.hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count))
            break
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        return text.isEmpty ? nil : text
    }

    /// The first photo for the query, or nil when Pixabay has none.
    public func find(_ query: String) async throws -> URL? {
        var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "key", value: key), URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "image_type", value: "photo"), URLQueryItem(name: "safesearch", value: "true"),
            URLQueryItem(name: "per_page", value: "3"), URLQueryItem(name: "lang", value: "en"),
        ]
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(from: components.url!)
        } catch {
            throw Failure.offline
        }
        if let http = response as? HTTPURLResponse, [400, 401, 403].contains(http.statusCode) { throw Failure.badKey }
        struct Reply: Decodable {
            struct Hit: Decodable { let webformatURL: String }
            let hits: [Hit]
        }
        guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { throw Failure.badResponse }
        return reply.hits.first.flatMap { URL(string: $0.webformatURL) }
    }
}
