import CoreGraphics
import Foundation
import ImageIO
import Vision

/// Reads Korean text in a picture with Apple's Vision framework, on the device (S-022).
public enum TextRecognizer {
    public enum Failure: LocalizedError, Equatable {
        case notAPicture
        case noKorean
        public var errorDescription: String? {
            switch self {
            case .notAPicture: "Kkul can't open this file as a picture."
            case .noKorean: "No Korean text found in this picture."
            }
        }
    }

    /// The lines of text in the picture, top to bottom, left to right.
    /// Throws `noKorean` when none of them has Hangul in it.
    public static func lines(in image: CGImage) async throws -> [String] {
        var request = RecognizeTextRequest()
        request.recognitionLanguages = [Locale.Language(identifier: "ko-KR"), Locale.Language(identifier: "en-US")]
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let observations = try await request.perform(on: image)
        // Vision's origin is bottom left; a line is "above" when its top is higher.
        let sorted = observations.sorted { a, b in
            let ay = a.boundingBox.origin.y + a.boundingBox.height, by = b.boundingBox.origin.y + b.boundingBox.height
            if abs(ay - by) > min(a.boundingBox.height, b.boundingBox.height) / 2 { return ay > by }
            return a.boundingBox.origin.x < b.boundingBox.origin.x
        }
        let lines = sorted.compactMap { $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard lines.contains(where: { $0.unicodeScalars.contains(where: Hangul.isSyllable) }) else { throw Failure.noKorean }
        return lines
    }

    public static func lines(inImageData data: Data) async throws -> [String] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw Failure.notAPicture }
        return try await lines(in: image)
    }
}
