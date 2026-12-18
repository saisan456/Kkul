import Foundation

/// What the study log records (S-033): a text mined, a word sent to Anki, a grammar point marked,
/// a card answered in Review (S-041).
public enum StudyKind: String, Sendable, CaseIterable, Codable {
    case mined, added, grammar, reviewed
}

/// One entry of the study log, as plain values.
public struct StudyRecord: Sendable, Hashable {
    public let kind: StudyKind
    public let date: Date
    /// The word for `added` (its dictionary form), the mark id for `grammar`, the session id for `mined`.
    public let subject: String
    /// Characters in the text for `mined`; 1 otherwise.
    public let amount: Int
    /// For `added`: the word's level and frequency rank (0 when unknown).
    public let level: WordLevel?
    public let frequencyRank: Int

    public init(kind: StudyKind, date: Date, subject: String, amount: Int = 1, level: WordLevel? = nil, frequencyRank: Int = 0) {
        self.kind = kind
        self.date = date
        self.subject = subject
        self.amount = amount
        self.level = level
        self.frequencyRank = frequencyRank
    }
}

/// The four daily grids on the Stats page (S-029).
public enum StatsCategory: Int, Sendable, CaseIterable, Identifiable {
    case activity, mined, added, grammar
    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .activity: "Activity"
        case .mined: "Mined"
        case .added: "Added to Anki"
        case .grammar: "Grammar"
        }
    }

    /// The category after this one, wrapping around (the grid's › button).
    public func step(_ offset: Int) -> StatsCategory {
        let all = Self.allCases
        return all[((rawValue + offset) % all.count + all.count) % all.count]
    }
}

/// One day of the grid.
public struct StudyDay: Sendable, Hashable, Identifiable {
    public let date: Date
    /// Texts mined that day.
    public let mined: Int
    /// Words added to Anki that day.
    public let added: Int
    /// Grammar points marked Learning or Known that day (each point once).
    public let grammar: Int
    /// Cards answered in Review that day. Counts toward Activity only.
    public let reviewed: Int
    public var id: Date { date }

    public init(date: Date, mined: Int, added: Int, grammar: Int, reviewed: Int = 0) {
        self.date = date
        self.mined = mined
        self.added = added
        self.grammar = grammar
        self.reviewed = reviewed
    }

    public var isActive: Bool { mined + added + grammar + reviewed > 0 }

    public func count(_ category: StatsCategory) -> Int {
        switch category {
        case .activity: (mined > 0 ? 1 : 0) + (added > 0 ? 1 : 0) + (grammar > 0 ? 1 : 0) + (reviewed > 0 ? 1 : 0)
        case .mined: mined
        case .added: added
        case .grammar: grammar
        }
    }

    /// 0 (nothing) to 4 (a big day): the cell's shade.
    public func shade(_ category: StatsCategory) -> Int {
        switch category {
        case .activity:
            let kinds = count(.activity)
            guard kinds > 0 else { return 0 }
            return min(4, kinds + (added > 15 || mined >= 2 ? 1 : 0))
        case .mined, .grammar:
            return min(4, count(category))
        case .added:
            switch added {
            case 0: return 0
            case 1...5: return 1
            case 6...15: return 2
            case 16...30: return 3
            default: return 4
            }
        }
    }
}

/// A badge on the Stats page (S-032).
public struct Milestone: Sendable, Hashable, Identifiable {
    public let id: String
    public let title: String
    public let isEarned: Bool
}

/// How far along one official grammar level is.
public struct GrammarLevelProgress: Sendable, Hashable, Identifiable {
    public let level: Int
    public let total: Int
    public let known: Int
    public let learning: Int
    public var id: Int { level }
    public var name: String { OfficialGrammar.levelName(level) }
    public var isComplete: Bool { total > 0 && known == total }
}

/// Everything the Stats page shows, worked out from the study log (S-028–S-032).
/// Days run midnight to midnight in `calendar`; the grid covers 53 week columns ending this week.
public struct StudyStats: Sendable {
    public static let wordMilestones = [100, 500, 1_000, 2_000, 3_000, 5_000, 10_000]
    public static let streakMilestones = [7, 30, 100]
    /// The vocabulary card's coverage bands: the most common N words.
    public static let coverageBands = [1_000, 5_000, 10_000]

    /// The grid's days, oldest first, starting on the calendar's first weekday 52 weeks back.
    public let days: [StudyDay]
    public let today: Date
    public let calendar: Calendar

    /// Words in Anki through Kkul, all time.
    public let wordsAdded: Int
    public let textsMined: Int
    public let charactersMined: Int
    public let wordsByLevel: [WordLevel: Int]
    /// Distinct words with a known frequency rank, sorted, for coverage.
    private let ranks: [Int]
    private let allDays: [Date: StudyDay]
    private let firstDay: Date?

    public init(records: [StudyRecord], today: Date = .now, calendar: Calendar = .current) {
        self.calendar = calendar
        let todayStart = calendar.startOfDay(for: today)
        self.today = todayStart

        var mined: [Date: Int] = [:], added: [Date: Int] = [:], grammar: [Date: Set<String>] = [:], reviewed: [Date: Int] = [:]
        var chars = 0, minedCount = 0, addedCount = 0
        var levels: [WordLevel: Int] = [:]
        var rankByWord: [String: Int] = [:]
        for record in records {
            let day = calendar.startOfDay(for: record.date)
            switch record.kind {
            case .mined:
                mined[day, default: 0] += 1
                minedCount += 1
                chars += record.amount
            case .added:
                added[day, default: 0] += 1
                addedCount += 1
                if let level = record.level { levels[level, default: 0] += 1 }
                if record.frequencyRank > 0 { rankByWord[record.subject] = record.frequencyRank }
            case .grammar:
                grammar[day, default: []].insert(record.subject)
            case .reviewed:
                reviewed[day, default: 0] += 1
            }
        }
        var all: [Date: StudyDay] = [:]
        for day in Set(mined.keys).union(added.keys).union(grammar.keys).union(reviewed.keys) {
            all[day] = StudyDay(date: day, mined: mined[day] ?? 0, added: added[day] ?? 0, grammar: grammar[day]?.count ?? 0,
                                reviewed: reviewed[day] ?? 0)
        }
        allDays = all
        firstDay = all.keys.min()
        wordsAdded = addedCount
        textsMined = minedCount
        charactersMined = chars
        wordsByLevel = levels
        ranks = rankByWord.values.sorted()

        let weekStart = calendar.dateInterval(of: .weekOfYear, for: todayStart)?.start ?? todayStart
        let gridStart = calendar.date(byAdding: .weekOfYear, value: -52, to: weekStart) ?? weekStart
        var grid: [StudyDay] = []
        var day = gridStart
        while day <= todayStart {
            grid.append(all[day] ?? StudyDay(date: day, mined: 0, added: 0, grammar: 0))
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = calendar.startOfDay(for: next)
        }
        days = grid
    }

    /// Whether nothing has been logged yet (the empty state).
    public var isEmpty: Bool { allDays.isEmpty }

    /// The grid's total for a category: active days for Activity, otherwise the sum.
    public func total(_ category: StatsCategory) -> Int {
        category == .activity ? days.filter(\.isActive).count : days.reduce(0) { $0 + $1.count(category) }
    }

    /// The current streak and the best one ever, in days. Today without activity yet
    /// doesn't break a streak that ran through yesterday.
    public func streak(_ category: StatsCategory) -> (current: Int, best: Int) {
        let hit: (StudyDay?) -> Bool = { ($0?.count(category) ?? 0) > 0 }
        var best = 0, run = 0
        if let first = firstDay {
            var day = first
            while day <= today {
                run = hit(allDays[day]) ? run + 1 : 0
                best = max(best, run)
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = calendar.startOfDay(for: next)
            }
        }
        var current = 0
        var day = hit(allDays[today]) ? today : (calendar.date(byAdding: .day, value: -1, to: today) ?? today)
        while hit(allDays[calendar.startOfDay(for: day)]) {
            current += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return (current, best)
    }

    /// The last `weeks` weeks of a category, oldest first, each the seven days ending on a
    /// weekday like today (the headline cards' trend lines).
    public func weekly(_ category: StatsCategory, weeks: Int = 12) -> [Int] {
        (0..<weeks).reversed().map { back in
            (0..<7).reduce(0) { sum, offset in
                guard let date = calendar.date(byAdding: .day, value: -(back * 7 + offset), to: today) else { return sum }
                let day = allDays[calendar.startOfDay(for: date)]
                return sum + (category == .activity ? (day?.isActive == true ? 1 : 0) : (day?.count(category) ?? 0))
            }
        }
    }

    /// The last seven days of a category, today included.
    public func thisWeek(_ category: StatsCategory) -> Int { weekly(category, weeks: 1).first ?? 0 }

    /// The share of the most common `top` words you've added, 0…1.
    public func coverage(top: Int) -> Double {
        guard top > 0 else { return 0 }
        var low = 0, high = ranks.count
        while low < high {
            let mid = (low + high) / 2
            if ranks[mid] <= top { low = mid + 1 } else { high = mid }
        }
        return min(1, Double(low) / Double(top))
    }

    /// Every badge, earned or not, in the order the card shows them.
    public func milestones(grammar: [GrammarLevelProgress]) -> [Milestone] {
        let best = streak(.activity).best
        var list = Self.wordMilestones.map {
            Milestone(id: "words-\($0)", title: "\($0.formatted()) words", isEarned: wordsAdded >= $0)
        }
        list += Self.streakMilestones.map {
            Milestone(id: "streak-\($0)", title: "\($0)-day streak", isEarned: best >= $0)
        }
        list += grammar.map {
            Milestone(id: "grammar-\($0.level)", title: $0.name, isEarned: $0.isComplete)
        }
        return list
    }

    /// The next word count to reach, or nil past the last one.
    public var nextWordMilestone: Int? { Self.wordMilestones.first { $0 > wordsAdded } }

    /// When Anki created a note: its id is the creation time in milliseconds.
    /// Nil for ids that can't be a time (before Anki existed, or in the future).
    public static func date(fromAnkiNoteID id: Int, now: Date = .now) -> Date? {
        let date = Date(timeIntervalSince1970: TimeInterval(id) / 1000)
        let earliest = Date(timeIntervalSince1970: 1_136_073_600) // 2006, Anki's first year
        return date >= earliest && date <= now.addingTimeInterval(86_400) ? date : nil
    }

    /// Known and learning points for each official level. `statuses` maps a mark id to
    /// "known" or "learning"; a course point counts for the official items taught as it.
    public static func grammarProgress(statuses: [String: String], catalog: GrammarCatalog = .of(.nikl)) -> [GrammarLevelProgress] {
        var byLevel: [Int: (total: Int, known: Int, learning: Int)] = [:]
        for point in catalog.points {
            guard let level = point.official?.level else { continue }
            var entry = byLevel[level] ?? (0, 0, 0)
            entry.total += 1
            switch statuses[point.markID] {
            case "known": entry.known += 1
            case "learning": entry.learning += 1
            default: break
            }
            byLevel[level] = entry
        }
        return byLevel.keys.sorted().map {
            let entry = byLevel[$0]!
            return GrammarLevelProgress(level: $0, total: entry.total, known: entry.known, learning: entry.learning)
        }
    }

    /// The first point not yet Known, in list order: Learning ones first, then New (Up next).
    public static func nextGrammarPoint(statuses: [String: String], catalog: GrammarCatalog = .of(.nikl)) -> GrammarPoint? {
        let ordered = catalog.lessons.flatMap(\.points)
        return ordered.first { statuses[$0.markID] == "learning" } ?? ordered.first { statuses[$0.markID] == nil }
    }
}
