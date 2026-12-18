import Foundation
import Testing
@testable import KkulKit

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
    calendar.firstWeekday = 1
    return calendar
}()

private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
    calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
}

private let today = date(2026, 11, 22, 18)

@Test func gridCoversAYearOfWholeWeeks() {
    let stats = StudyStats(records: [], today: today, calendar: calendar)
    #expect(stats.isEmpty)
    #expect(calendar.component(.weekday, from: stats.days.first!.date) == calendar.firstWeekday)
    #expect(stats.days.last!.date == calendar.startOfDay(for: today))
    #expect(stats.days.count == 52 * 7 + 1) // 22 Nov 2026 is a Sunday
}

@Test func daysCountEachKind() {
    let records = [
        StudyRecord(kind: .mined, date: date(2026, 11, 20, 9), subject: "s1", amount: 300),
        StudyRecord(kind: .added, date: date(2026, 11, 20, 10), subject: "날씨", level: .beginner, frequencyRank: 800),
        StudyRecord(kind: .added, date: date(2026, 11, 20, 23), subject: "친구", level: .beginner, frequencyRank: 120),
        StudyRecord(kind: .grammar, date: date(2026, 11, 20, 11), subject: "can-cant"),
        StudyRecord(kind: .grammar, date: date(2026, 11, 20, 12), subject: "can-cant"),
    ]
    let stats = StudyStats(records: records, today: today, calendar: calendar)
    let day = stats.days.first { $0.date == calendar.startOfDay(for: date(2026, 11, 20)) }!
    #expect(day.mined == 1 && day.added == 2 && day.grammar == 1)
    #expect(day.count(.activity) == 3)
    #expect(stats.total(.activity) == 1 && stats.total(.added) == 2)
    #expect(stats.wordsAdded == 2 && stats.textsMined == 1 && stats.charactersMined == 300)
    #expect(stats.wordsByLevel[.beginner] == 2)
}

@Test("Added shades", arguments: [(0, 0), (1, 1), (5, 1), (6, 2), (15, 2), (16, 3), (30, 3), (31, 4)])
func addedShade(added: Int, shade: Int) {
    #expect(StudyDay(date: today, mined: 0, added: added, grammar: 0).shade(.added) == shade)
}

@Test func activityShade() {
    #expect(StudyDay(date: today, mined: 0, added: 0, grammar: 0).shade(.activity) == 0)
    #expect(StudyDay(date: today, mined: 0, added: 3, grammar: 0).shade(.activity) == 1)
    #expect(StudyDay(date: today, mined: 1, added: 3, grammar: 1).shade(.activity) == 3)
    #expect(StudyDay(date: today, mined: 2, added: 20, grammar: 1).shade(.activity) == 4)
    #expect(StudyDay(date: today, mined: 6, added: 0, grammar: 0).shade(.mined) == 4)
}

@Test func streakSurvivesATodayWithoutActivity() {
    let records = (1...5).map { StudyRecord(kind: .added, date: date(2026, 11, 22 - $0), subject: "w\($0)") }
        + [StudyRecord(kind: .added, date: date(2026, 11, 10), subject: "old")]
    let stats = StudyStats(records: records, today: today, calendar: calendar)
    #expect(stats.streak(.activity) == (5, 5))
    #expect(stats.streak(.grammar) == (0, 0))
}

@Test func streakBreaksAfterAMissedDay() {
    let records = [date(2026, 11, 22), date(2026, 11, 20), date(2026, 11, 19)].map {
        StudyRecord(kind: .mined, date: $0, subject: "s")
    }
    #expect(StudyStats(records: records, today: today, calendar: calendar).streak(.mined) == (1, 2))
}

@Test func streakCrossesDaylightSavingChanges() {
    // Berlin leaves summer time on 25 Oct 2026: that day has 25 hours.
    let records = (0..<10).map { StudyRecord(kind: .added, date: date(2026, 10, 20 + $0, 1), subject: "w\($0)") }
    let stats = StudyStats(records: records, today: date(2026, 10, 29, 20), calendar: calendar)
    #expect(stats.streak(.added) == (10, 10))
}

@Test func weeklyTrendEndsToday() {
    let records = [
        StudyRecord(kind: .added, date: date(2026, 11, 22), subject: "a"),
        StudyRecord(kind: .added, date: date(2026, 11, 16), subject: "b"),
        StudyRecord(kind: .added, date: date(2026, 11, 15), subject: "c"),
    ]
    let stats = StudyStats(records: records, today: today, calendar: calendar)
    let weeks = stats.weekly(.added, weeks: 3)
    #expect(weeks == [0, 1, 2])
    #expect(stats.thisWeek(.added) == 2)
}

@Test func coverageCountsDistinctCommonWords() {
    let records = [
        StudyRecord(kind: .added, date: today, subject: "친구", frequencyRank: 120),
        StudyRecord(kind: .added, date: today, subject: "친구", frequencyRank: 120),
        StudyRecord(kind: .added, date: today, subject: "날씨", frequencyRank: 900),
        StudyRecord(kind: .added, date: today, subject: "그리움", frequencyRank: 7_000),
        StudyRecord(kind: .added, date: today, subject: "헐"),
    ]
    let stats = StudyStats(records: records, today: today, calendar: calendar)
    #expect(stats.coverage(top: 1_000) == 2.0 / 1_000)
    #expect(stats.coverage(top: 10_000) == 3.0 / 10_000)
}

@Test func milestonesAndNext() {
    let records = (0..<120).map { StudyRecord(kind: .added, date: today, subject: "w\($0)") }
    let stats = StudyStats(records: records, today: today, calendar: calendar)
    let list = stats.milestones(grammar: [GrammarLevelProgress(level: 1, total: 2, known: 2, learning: 0)])
    #expect(list.first { $0.id == "words-100" }?.isEarned == true)
    #expect(list.first { $0.id == "words-500" }?.isEarned == false)
    #expect(list.first { $0.id == "grammar-1" }?.isEarned == true)
    #expect(stats.nextWordMilestone == 500)
}

@Test func ankiNoteIDsAreCreationTimes() {
    let now = Date(timeIntervalSince1970: 1_795_000_000)
    #expect(StudyStats.date(fromAnkiNoteID: 1_700_000_000_123, now: now) == Date(timeIntervalSince1970: 1_700_000_000.123))
    #expect(StudyStats.date(fromAnkiNoteID: 42, now: now) == nil)
    #expect(StudyStats.date(fromAnkiNoteID: 1_900_000_000_000, now: now) == nil)
}

@Test func grammarProgressPerOfficialLevel() {
    let progress = StudyStats.grammarProgress(statuses: [:])
    #expect(progress.map(\.total) == [45, 45, 67, 67, 56, 56])
    let nikl = GrammarCatalog.of(.nikl)
    #if PRIVATE_COURSE
    let shared = nikl.points.first { $0.sameAs != nil && $0.official?.level == 1 }!
    #else
    let shared = nikl.points.first { $0.official?.level == 1 }!
    #endif
    let marked = StudyStats.grammarProgress(statuses: [shared.markID: "known"])
    #expect(marked[0].known == 1)
    #expect(StudyStats.nextGrammarPoint(statuses: [:])?.official?.level == 1)
    #expect(StudyStats.nextGrammarPoint(statuses: [shared.markID: "learning"])?.markID == shared.markID)
}

@Test func categoriesWrapAround() {
    #expect(StatsCategory.activity.step(-1) == .grammar)
    #expect(StatsCategory.grammar.step(1) == .activity)
}

@Test func reviewDaysCountAsActivityOnly() {
    let calendar = Calendar(identifier: .gregorian)
    let today = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_790_000_000))
    let records = (0..<3).map { _ in StudyRecord(kind: .reviewed, date: today, subject: "card") }
    let stats = StudyStats(records: records, today: today, calendar: calendar)
    #expect(stats.days.last?.reviewed == 3)
    #expect(stats.days.last?.count(.activity) == 1)
    #expect(stats.streak(.activity).current == 1)
    #expect(stats.total(.added) == 0)
    #expect(!stats.isEmpty)
}
