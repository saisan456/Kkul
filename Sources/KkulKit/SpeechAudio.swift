import CryptoKit
import Foundation

/// Korean audio for a word, made offline with macOS's speech voices (`say`), as AAC in an .m4a file,
/// which Anki plays on desktop, iOS, and Android.
public struct SpeechAudio: Sendable {
    public static let defaultVoice = "Yuna"
    public let voice: String

    public init(voice: String = SpeechAudio.defaultVoice) {
        self.voice = voice
    }

    public enum Failure: LocalizedError, Equatable {
        case noVoice(String)
        case failed
        public var errorDescription: String? {
            switch self {
            case .noVoice(let voice): "The Korean voice \(voice) isn't installed. Add one in System Settings > Accessibility > Spoken Content."
            case .failed: "Unable to make the audio."
            }
        }
    }

    /// The audio file's contents for `text`.
    public func make(_ text: String) throws -> Data {
        guard Self.koreanVoices().contains(voice) else { throw Failure.noVoice(voice) }
        let file = FileManager.default.temporaryDirectory.appending(path: "kkul-audio-\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: file) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        process.arguments = ["-v", voice, "-o", file.path, "--file-format=m4af", "--data-format=aac", "--", text]
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { throw Failure.failed }
        process.waitUntilExit()
        guard process.terminationStatus == 0, let data = try? Data(contentsOf: file), !data.isEmpty else { throw Failure.failed }
        return data
    }

    /// The media file name Kkul uses in Anki for a word's audio, stable per word and voice.
    public func fileName(for text: String) -> String {
        "kkul_\(Self.hash(text + "|" + voice)).m4a"
    }

    /// Names of the installed Korean voices, like "Yuna" or "Yuna (Premium)".
    public static func koreanVoices() -> [String] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        process.arguments = ["-v", "?"]
        let pipe = Pipe()
        process.standardOutput = pipe
        guard (try? process.run()) != nil else { return [] }
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return output.split(separator: "\n").compactMap { line in
            // "Yuna                ko_KR    # 안녕하세요…" or "Eddy (Korean (South Korea)) ko_KR    # …"
            guard let range = line.range(of: " ko_KR") else { return nil }
            var name = String(line[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            if name.hasSuffix("(Korean (South Korea))") {
                name = String(name.dropLast("(Korean (South Korea))".count)).trimmingCharacters(in: .whitespaces)
            }
            return name
        }
    }

    static func hash(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).prefix(6).map { String(format: "%02x", $0) }.joined()
    }
}
