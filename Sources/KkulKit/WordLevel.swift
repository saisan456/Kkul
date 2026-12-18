import Foundation

/// Beginner, Intermediate, or Advanced (glossary: Level).
public enum WordLevel: String, CaseIterable, Sendable, Codable, Comparable {
    case beginner, intermediate, advanced

    public var title: String {
        switch self {
        case .beginner: "Beginner"
        case .intermediate: "Intermediate"
        case .advanced: "Advanced"
        }
    }

    /// The Anki subdeck, like "1 Beginner".
    public var deckName: String {
        "\(Self.allCases.firstIndex(of: self)! + 1) \(title)"
    }

    /// Words the frequency list ranks at or above this are Beginner.
    public static let beginnerRank = 3_000
    /// Words ranked at or above this (and below beginnerRank) are Intermediate.
    public static let intermediateRank = 10_000

    /// KRDICT's level first, then the frequency rank, then Advanced.
    public init(dictionaryLevel: String, frequencyRank: Int?) {
        switch dictionaryLevel {
        case "초급": self = .beginner
        case "중급": self = .intermediate
        case "고급": self = .advanced
        default:
            guard let rank = frequencyRank else { self = .advanced; return }
            self = rank <= Self.beginnerRank ? .beginner : rank <= Self.intermediateRank ? .intermediate : .advanced
        }
    }

    public static func < (a: WordLevel, b: WordLevel) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }
}

/// The short English meaning used on the reverse card (glossary: Short Translation).
public enum ShortTranslation {
    public static let maxLength = 30

    /// The first sense, cut at the first ";", with parentheses removed, at most
    /// 30 characters, cut at a word boundary.
    public static func make(from senses: [String]) -> String {
        guard let first = senses.first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) else { return "" }
        var text = first.components(separatedBy: ";")[0]
        text = text.replacingOccurrences(of: "\\([^)]*\\)", with: "", options: .regularExpression)
        text = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: " ,.").union(.whitespaces))
        guard text.count > maxLength else { return text }
        var cut = ""
        for word in text.split(separator: " ") {
            let next = cut.isEmpty ? String(word) : cut + " " + word
            if next.count > maxLength - 1 { break }
            cut = next
        }
        if cut.isEmpty { cut = String(text.prefix(maxLength - 1)) }
        return cut.trimmingCharacters(in: CharacterSet(charactersIn: " ,.")) + "…"
    }
}
