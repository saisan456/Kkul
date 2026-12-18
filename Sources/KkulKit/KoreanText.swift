import Foundation

/// Text rules shared by the analyzer and the app. Logic lives in this
/// library so tests can run it without the app.
public enum KoreanText {
    /// Normalizes Hangul to precomposed form (NFC), trims spaces and line
    /// breaks, and collapses inner runs of spaces.
    public static func clean(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}

extension KoreanText {
    /// Normalizes Hangul to NFC and line endings to \n, keeping the lines.
    public static func normalizeLines(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }
}

extension KoreanText {
    /// Removes subtitle markup from one line: tags like <i>, notes like [음악], and ♪.
    public static func stripSubtitleMarkup(_ line: String) -> String {
        line.replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\[[^\\]]*\\]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "[♪♫]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }
}

extension KoreanText {
    /// The spoken lines of a subtitle file (.srt, .vtt, .ass/.ssa), or the text as is for other files (S-018).
    /// Cue numbers, timestamps, WEBVTT headers, ASS styling ({\i1}) and \N breaks are removed.
    public static func subtitleText(_ text: String, fileExtension: String) -> String {
        let lines = normalizeLines(text).components(separatedBy: "\n")
        var out: [String] = []
        switch fileExtension.lowercased() {
        case "ass", "ssa":
            for line in lines where line.hasPrefix("Dialogue:") {
                // Dialogue: Layer,Start,End,Style,Name,MarginL,MarginR,MarginV,Effect,Text
                let fields = line.dropFirst("Dialogue:".count).split(separator: ",", maxSplits: 9, omittingEmptySubsequences: false)
                guard fields.count == 10 else { continue }
                let spoken = String(fields[9])
                    .replacingOccurrences(of: "\\{[^}]*\\}", with: "", options: .regularExpression)
                    .replacingOccurrences(of: "\\N", with: "\n").replacingOccurrences(of: "\\n", with: "\n")
                out.append(contentsOf: spoken.components(separatedBy: "\n"))
            }
        case "srt", "vtt":
            for line in lines {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty || trimmed == "WEBVTT" || trimmed.hasPrefix("NOTE") || Int(trimmed) != nil { continue }
                if trimmed.contains("-->") { continue }
                out.append(trimmed)
            }
        default:
            return normalizeLines(text)
        }
        return out.map(stripSubtitleMarkup).filter { !$0.isEmpty }.joined(separator: "\n")
    }
}
