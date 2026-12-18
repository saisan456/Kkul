import Foundation

/// How well you know a word (S-039), by its dictionary form. Not to be confused with
/// `WordStatus`, a mined word's place in the Add to Anki pipeline.
public enum WordKnowledge: String, CaseIterable, Sendable, Codable {
    /// Never met.
    case new
    /// Met in a mined text or a hover lookup.
    case seen
    /// In the Anki deck: added by Kkul or already there.
    case learning
    /// You marked it known.
    case known
    /// You unticked it: no color, not counted for or against you.
    case ignored

    /// Counts as understood in the comprehension score.
    public var countsAsKnown: Bool { self == .learning || self == .known }
    /// Counts in the score at all.
    public var isCounted: Bool { self != .ignored }

    /// How far along, for picking the least-known word of a chunk.
    var progress: Int {
        switch self {
        case .new: 0
        case .seen: 1
        case .learning: 2
        case .known: 3
        case .ignored: 4
        }
    }

    /// The status a word shows: your own choice (Ignored, Known) wins, then the Anki deck,
    /// then having met it.
    public static func resolve(mark: WordMarkKind, inDeck: Bool, seen: Bool) -> WordKnowledge {
        switch mark {
        case .ignored: return .ignored
        case .known: return .known
        case .none: return inDeck ? .learning : seen ? .seen : .new
        }
    }
}

/// What you chose for a word yourself.
public enum WordMarkKind: String, CaseIterable, Sendable, Codable {
    case none, known, ignored
}
