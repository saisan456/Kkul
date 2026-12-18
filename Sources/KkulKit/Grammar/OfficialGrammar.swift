import Foundation
#if PRIVATE_COURSE
import PrivateCourse
#endif

/// NIKL's official grammar list (국제 통용 한국어 표준 교육과정), 336 items in six levels (S-027).
/// `list` is generated from NIKL's spreadsheet; the explanations in `level1`…`level6` are written for Kkul,
/// keyed by NIKL's item number. Every entry carries its own full text.
public enum OfficialGrammar {
    struct Item: Decodable {
        let n: Int
        let level: Int
        let category: String
        let form: String
        let variants: String
        let sense: String
    }

    struct Entry: Decodable {
        let n: Int
        let title: String?
        let pattern: String?
        let meaning: String?
        let japanese: String?
        let forms: [String]?
        let notes: [String]?
        let examples: [GrammarPoint.Example]?
        /// NIKL numbers.
        let related: [Int]?
        let detect: [String]?
    }

    /// Lesson order inside a level, and each category's English name.
    public static let categories: [(korean: String, english: String)] = [
        ("조사", "Particles"), ("선어말어미", "Pre-final Endings"), ("연결어미", "Connective Endings"),
        ("전성어미", "Noun and Modifier Endings"), ("종결어미", "Sentence Endings"), ("표현", "Expressions"),
    ]

    public static func levelName(_ level: Int) -> String {
        switch level {
        case 1, 2: "Beginner \(level)"
        case 3, 4: "Intermediate \(level - 2)"
        default: "Advanced \(level - 4)"
        }
    }

    static let contentParts = [level1, level2, level3, level4, level5, level6]

    static func load() throws -> GrammarCatalog {
        let decoder = JSONDecoder()
        let items = try decoder.decode([Item].self, from: Data(list.utf8))
        var entries: [Int: Entry] = [:]
        for part in contentParts {
            for entry in try decoder.decode([Entry].self, from: Data(part.utf8)) { entries[entry.n] = entry }
        }
        var titles: [Int: String] = [:]
        let points = items.map { item -> GrammarPoint in
            let entry = entries[item.n]
            let categoryIndex = (categories.firstIndex { $0.korean == item.category } ?? 5) + 1
            let lesson = item.level * 10 + categoryIndex
            titles[lesson] = "Level \(item.level) · \(categories[categoryIndex - 1].english)"
            let related = (entry?.related ?? []).map { "nikl-\($0)" }
            #if PRIVATE_COURSE
            let sameAs = BeginnerGrammar.officialTwins[item.n]
            #else
            let sameAs: String? = nil
            #endif
            return GrammarPoint(
                id: "nikl-\(item.n)", lesson: lesson,
                title: entry?.title ?? item.form,
                pattern: entry?.pattern ?? item.form,
                meaning: entry?.meaning ?? "",
                japanese: entry?.japanese,
                forms: entry?.forms ?? [],
                notes: entry?.notes ?? [],
                examples: entry?.examples ?? [],
                related: related.filter { $0 != "nikl-\(item.n)" },
                detect: entry?.detect ?? [],
                official: GrammarPoint.Official(number: item.n, level: item.level, category: item.category,
                                                form: item.form, variants: item.variants, sense: item.sense),
                sameAs: sameAs)
        }
        // Lesson order: level, then category, then NIKL's number.
        let sorted = points.sorted { ($0.lesson, $0.official!.number) < ($1.lesson, $1.official!.number) }
        return GrammarCatalog(source: .nikl, points: sorted, lessonTitles: titles)
    }
}

extension GrammarCatalog {
    /// NIKL's official list, levels 1–6.
    public static let official: GrammarCatalog = {
        do { return try OfficialGrammar.load() } catch {
            fatalError("The official grammar catalog is broken: \(error)")
        }
    }()
}
