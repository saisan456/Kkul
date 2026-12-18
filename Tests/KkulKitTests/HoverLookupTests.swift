import CoreGraphics
import Foundation
import Testing
@testable import KkulKit

@Test func chunkUnderThePointer() {
    let text = "오늘은 날씨가 좋아서 친구랑 갔어요."
    #expect(HoverText.chunk(in: text, at: 5)?.chunk == "날씨가")
    #expect(HoverText.chunk(in: text, at: 4)?.range == NSRange(location: 4, length: 3))
    #expect(HoverText.chunk(in: text, at: 3) == nil) // a space
    #expect(HoverText.chunk(in: text, at: 17)?.chunk == "갔어요")
    #expect(HoverText.chunk(in: text, at: 19) == nil) // the full stop
    #expect(HoverText.chunk(in: "Hello 세계!", at: 7)?.chunk == "세계")
}

@Test func sentenceAroundThePointer() {
    let text = "첫 문장이에요. 오늘은 날씨가 좋아요! 끝."
    #expect(HoverText.sentence(in: text, around: 12) == "오늘은 날씨가 좋아요!")
    #expect(HoverText.sentence(in: "한 줄\n두 줄", around: 5) == "두 줄")
}

@Test func characterUnderAPointOnARecognizedLine() {
    let boxes = (0..<4).map { CGRect(x: 0.1 + CGFloat($0) * 0.1, y: 0.4, width: 0.1, height: 0.2) }
    let line = RecognizedLine(text: "날씨 좋", box: CGRect(x: 0.1, y: 0.4, width: 0.4, height: 0.2), characterBoxes: boxes)
    #expect(line.offset(at: CGPoint(x: 0.25, y: 0.5)) == 1)
    #expect(line.offset(at: CGPoint(x: 0.25, y: 0.95)) == nil)
    let union = line.box(for: NSRange(location: 0, length: 2))
    #expect(abs(union.minX - 0.1) < 1e-9 && abs(union.width - 0.2) < 1e-9)
}
