import CoreGraphics
import Foundation
import Vision

/// The Korean word under the pointer, found in a line of text (S-036, hover lookup).
public enum HoverText {
    /// The run of Hangul syllables (an eojeol like 갔어요 or 친구랑) around a UTF-16 offset,
    /// and its range in UTF-16 units. Nil when the offset isn't on Hangul.
    /// Accessibility ranges count UTF-16 units; every Hangul syllable is one.
    public static func chunk(in text: String, at offset: Int) -> (chunk: String, range: NSRange)? {
        let units = Array(text.utf16)
        guard offset >= 0, offset < units.count, isSyllable(units[offset]) else { return nil }
        var start = offset, end = offset + 1
        while start > 0, isSyllable(units[start - 1]) { start -= 1 }
        while end < units.count, isSyllable(units[end]) { end += 1 }
        let chunk = String(utf16CodeUnits: Array(units[start..<end]), count: end - start)
        return (chunk, NSRange(location: start, length: end - start))
    }

    /// The sentence around a UTF-16 offset, for the card's example and "Mine the line".
    public static func sentence(in text: String, around offset: Int) -> String {
        let units = Array(text.utf16)
        guard !units.isEmpty else { return "" }
        let enders = Set(".!?。\n".utf16)
        let at = min(max(offset, 0), units.count - 1)
        var start = at, end = at
        while start > 0, !enders.contains(units[start - 1]) { start -= 1 }
        while end < units.count, !enders.contains(units[end]) { end += 1 }
        if end < units.count, units[end] != 0x0A { end += 1 }
        return String(utf16CodeUnits: Array(units[start..<end]), count: end - start).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isSyllable(_ unit: UInt16) -> Bool { (0xAC00...0xD7A3).contains(unit) }
}

extension WordFinder {
    /// The dictionary words a chunk is read as, the first one starting at the chunk's start
    /// (갔어요 → 가다; 보고싶어 → 보다, 싶다). Empty when the dictionaries don't know it.
    public func lookup(_ chunk: String, sentence: String = "") throws -> [FoundWord] {
        let context = sentence.isEmpty ? chunk : sentence
        var parses: [Parse]?
        if let kiwi, let range = Self.chunkRanges(in: context).first(where: { $0.0 == chunk })?.1 {
            parses = try analyze(chunk, kiwi: kiwi.analyze(context).filter { range.contains($0.offset) })
        }
        return try (parses ?? analyze(chunk)).map { try makeWord($0, sentence: context) }
    }
}

/// One line of text read from a picture, with a box per character, so the character under the
/// pointer can be found. Boxes are in the picture's normalized space, origin at the bottom left.
public struct RecognizedLine: Sendable {
    public let text: String
    public let box: CGRect
    /// One box per UTF-16 unit of `text` (CGRect.null where Vision gave none).
    public let characterBoxes: [CGRect]

    /// The UTF-16 offset of the character at a normalized point, if it's on this line.
    public func offset(at point: CGPoint) -> Int? {
        guard box.insetBy(dx: -box.height * 0.2, dy: -box.height * 0.3).contains(point) else { return nil }
        var best: (Int, CGFloat)?
        for (index, rect) in characterBoxes.enumerated() where !rect.isNull {
            if rect.contains(point) { return index }
            let distance = abs(rect.midX - point.x)
            if best == nil || distance < best!.1 { best = (index, distance) }
        }
        return best?.0
    }

    /// The box around a range of characters.
    public func box(for range: NSRange) -> CGRect {
        let rects = characterBoxes[max(0, range.location)..<min(characterBoxes.count, range.location + range.length)].filter { !$0.isNull }
        return rects.reduce(CGRect.null) { $0.union($1) }
    }
}

extension TextRecognizer {
    /// The lines in a small picture (around the pointer), with per-character boxes for lines with Hangul.
    public static func linesWithBoxes(in image: CGImage) async throws -> [RecognizedLine] {
        var request = RecognizeTextRequest()
        request.recognitionLanguages = [Locale.Language(identifier: "ko-KR")]
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let observations = try await request.perform(on: image)
        return observations.compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let text = candidate.string
            guard text.unicodeScalars.contains(where: Hangul.isSyllable) else { return nil }
            var boxes: [CGRect] = []
            var index = text.startIndex
            while index < text.endIndex {
                let next = text.index(after: index)
                let rect = candidate.boundingBox(for: index..<next)?.boundingBox.cgRect ?? .null
                for _ in text[index..<next].utf16 { boxes.append(rect) }
                index = next
            }
            return RecognizedLine(text: text, box: observation.boundingBox.cgRect, characterBoxes: boxes)
        }
    }
}
