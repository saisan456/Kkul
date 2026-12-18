import Foundation
import Testing
@testable import KkulKit

/// Answers Pixabay searches from a table: query → JSON, or a status code.
final class StubPixabay: URLProtocol {
    nonisolated(unsafe) static var replies: [String: (Int, String)] = [:] // set before each test, read on the loader thread
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "pixabay.test" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let key = items.first { $0.name == "key" }?.value ?? ""
        let query = items.first { $0.name == "q" }?.value ?? ""
        let (status, body) = key == "good" ? (Self.replies[query] ?? (200, #"{"hits":[]}"#)) : (400, "[ERROR 400] Invalid or missing API key")
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!,
                            cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@Suite(.serialized) struct PictureFinderTests {
    func finder(key: String) -> PictureFinder {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubPixabay.self]
        return PictureFinder(key: key, baseURL: URL(string: "https://pixabay.test/api/")!, session: URLSession(configuration: configuration))
    }

    @Test func firstHit() async throws {
        StubPixabay.replies = ["weather": (200, #"{"total":2,"hits":[{"webformatURL":"https://cdn.test/a_640.jpg"},{"webformatURL":"https://cdn.test/b.jpg"}]}"#)]
        #expect(try await finder(key: "good").find("weather") == URL(string: "https://cdn.test/a_640.jpg"))
        #expect(try await finder(key: "good").find("nothing") == nil)
    }

    @Test func badKey() async {
        await #expect(throws: PictureFinder.Failure.badKey) { try await finder(key: "wrong").find("weather") }
    }

    @Test("Query", arguments: [
        ("weather", "weather"), ("be pretty", "pretty"), ("to eat", "eat"), ("tasty…", "tasty"),
        ("A bound noun used to indicate…", nil), ("", nil),
    ] as [(String, String?)])
    func query(_ short: String, expected: String?) {
        #expect(PictureFinder.query(for: short) == expected)
    }
}
