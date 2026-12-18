import Foundation

/// The six regions of the grammar trail, in walking order. Each has its own scene and season.
public enum TrailRegion: Int, Sendable, CaseIterable, Identifiable, Hashable {
    case seoul, bukhansan, jeonju, gyeongju, busan, jeju

    public var id: Int { rawValue }

    public var name: String {
        switch self {
        case .seoul: "Seoul"
        case .bukhansan: "Bukhansan"
        case .jeonju: "Jeonju"
        case .gyeongju: "Gyeongju"
        case .busan: "Busan"
        case .jeju: "Jeju"
        }
    }

    /// The file stem of its art: "seoul", "bukhansan"…
    public var slug: String { name.lowercased() }
}

/// One stop on the trail: a small group of grammar points learned together.
public struct TrailCheckpoint: Sendable, Identifiable, Hashable {
    /// "nikl-31-2".
    public let id: String
    /// Position on the whole trail, from 0.
    public let index: Int
    public let region: TrailRegion
    /// "Can and Can't", or "Particles 2".
    public let title: String
    /// "Level 3 · Particles · 2 of 3".
    public let subtitle: String
    /// The points, in course order.
    public let pointIDs: [String]
    /// The ids their marks are kept under (`GrammarPoint.markID`).
    public let markIDs: [String]
}

/// Where a checkpoint stands for the learner.
public enum TrailState: Sendable, Hashable {
    /// Every point is Known.
    case done
    /// The first checkpoint that isn't done: Kkul stands here.
    case current
    /// After the current checkpoint: opens once the ones before it are done.
    case locked
}

/// The whole trail for one course: its regions with their checkpoints, in order.
public struct Trail: Sendable {
    public struct Section: Sendable, Identifiable {
        public let region: TrailRegion
        public let checkpoints: [TrailCheckpoint]
        public var id: Int { region.rawValue }
    }

    public let source: GrammarSource
    public let sections: [Section]

    public var checkpoints: [TrailCheckpoint] { sections.flatMap(\.checkpoints) }

    /// About this many points make one Official checkpoint.
    public static let officialGroupSize = 5

    public init(catalog: GrammarCatalog) {
        source = catalog.source
        switch catalog.source {
        #if PRIVATE_COURSE
        case .course: sections = Trail.courseSections(catalog)
        #endif
        case .nikl: sections = Trail.officialSections(catalog)
        }
    }

    #if PRIVATE_COURSE
    /// The private course: one checkpoint per video, the videos split evenly over the six regions in order.
    private static func courseSections(_ catalog: GrammarCatalog) -> [Section] {
        let lessons = catalog.lessons
        let regions = TrailRegion.allCases
        var sections: [Section] = []
        var index = 0
        for (r, region) in regions.enumerated() {
            let start = lessons.count * r / regions.count, end = lessons.count * (r + 1) / regions.count
            let checkpoints = lessons[start..<end].map { lesson -> TrailCheckpoint in
                defer { index += 1 }
                return TrailCheckpoint(id: "course-\(lesson.number)", index: index, region: region,
                                       title: lesson.title, subtitle: "Video \(lesson.number)",
                                       pointIDs: lesson.points.map(\.id), markIDs: lesson.points.map(\.markID))
            }
            sections.append(Section(region: region, checkpoints: checkpoints))
        }
        return sections
    }
    #endif

    /// Official: level 1 is Seoul through level 6 is Jeju. Each level's lessons (particles,
    /// endings, expressions…) are cut into even groups of about five points.
    private static func officialSections(_ catalog: GrammarCatalog) -> [Section] {
        var index = 0
        return TrailRegion.allCases.map { region in
            let level = region.rawValue + 1
            let lessons = catalog.lessons.filter { $0.number / 10 == level }
            var checkpoints: [TrailCheckpoint] = []
            for lesson in lessons {
                let category = lesson.title.components(separatedBy: " · ").last ?? lesson.title
                for (g, group) in evenGroups(lesson.points, size: officialGroupSize).enumerated() {
                    let count = (lesson.points.count + officialGroupSize - 1) / officialGroupSize
                    let numbered = count > 1 ? "\(category) \(g + 1)" : category
                    checkpoints.append(TrailCheckpoint(
                        id: "nikl-\(lesson.number)-\(g + 1)", index: index, region: region, title: numbered,
                        subtitle: count > 1 ? "Level \(level) · \(g + 1) of \(count)" : "Level \(level)",
                        pointIDs: group.map(\.id), markIDs: group.map(\.markID)))
                    index += 1
                }
            }
            return Section(region: region, checkpoints: checkpoints)
        }
    }

    /// Splits `items` into ⌈count / size⌉ groups whose sizes differ by at most one.
    static func evenGroups<T>(_ items: [T], size: Int) -> [[T]] {
        guard !items.isEmpty else { return [] }
        let groups = (items.count + size - 1) / size
        return (0..<groups).map { g in Array(items[items.count * g / groups..<items.count * (g + 1) / groups]) }
    }

    /// The checkpoint a point belongs to.
    public func checkpoint(containing pointID: String) -> TrailCheckpoint? {
        checkpoints.first { $0.pointIDs.contains(pointID) }
    }

    public func checkpoint(_ id: String) -> TrailCheckpoint? { checkpoints.first { $0.id == id } }

    /// Each checkpoint's state, given the mark ids that are Known. Checkpoints open in order:
    /// the first one that isn't done is current and everything after it is locked.
    public func states(known: Set<String>) -> [String: TrailState] {
        var states: [String: TrailState] = [:]
        var foundCurrent = false
        for checkpoint in checkpoints {
            if foundCurrent {
                states[checkpoint.id] = .locked
            } else if checkpoint.markIDs.allSatisfy(known.contains) {
                states[checkpoint.id] = .done
            } else {
                states[checkpoint.id] = .current
                foundCurrent = true
            }
        }
        return states
    }

    /// The checkpoint Kkul stands on, or nil when the whole trail is done.
    public func current(known: Set<String>) -> TrailCheckpoint? {
        checkpoints.first { !$0.markIDs.allSatisfy(known.contains) }
    }

    /// Whether every checkpoint of a region is done: its stamp is earned.
    public func isStamped(_ region: TrailRegion, known: Set<String>) -> Bool {
        guard let section = sections.first(where: { $0.region == region }), !section.checkpoints.isEmpty else { return false }
        let states = states(known: known)
        return section.checkpoints.allSatisfy { states[$0.id] == .done }
    }
}
