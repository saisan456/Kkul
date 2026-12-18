import AppKit
import Testing
@testable import KkulKit

struct TextRecognizerTests {
    /// Black text on white, like a subtitle screenshot.
    static func picture(_ text: String, size: CGFloat = 44) -> CGImage {
        let canvas = NSSize(width: 900, height: 300)
        let image = NSImage(size: canvas)
        image.lockFocus()
        NSColor.white.setFill()
        NSRect(origin: .zero, size: canvas).fill()
        (text as NSString).draw(in: NSRect(x: 40, y: 40, width: 820, height: 220),
                                withAttributes: [.font: NSFont.systemFont(ofSize: size), .foregroundColor: NSColor.black])
        image.unlockFocus()
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    }

    @Test func readsKoreanLinesInOrder() async throws {
        let lines = try await TextRecognizer.lines(in: Self.picture("학교에서 친구를 만났어요.\n오늘은 날씨가 정말 좋네요!"))
        #expect(lines == ["학교에서 친구를 만났어요.", "오늘은 날씨가 정말 좋네요!"])
    }

    @Test func noKorean() async {
        await #expect(throws: TextRecognizer.Failure.noKorean) { try await TextRecognizer.lines(in: Self.picture("Hello there")) }
    }

    @Test func notAPicture() async {
        await #expect(throws: TextRecognizer.Failure.notAPicture) { try await TextRecognizer.lines(inImageData: Data("nope".utf8)) }
    }
}
