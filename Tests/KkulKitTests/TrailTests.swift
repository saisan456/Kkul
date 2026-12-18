import Foundation
import Testing
@testable import KkulKit

struct TrailTests {
    #if PRIVATE_COURSE
    @Test func courseIsOneCheckpointPerVideoSplitOverSixRegions() {
        let trail = Trail(catalog: .beginner)
        #expect(trail.sections.map(\.region) == TrailRegion.allCases)
        #expect(trail.checkpoints.count == GrammarCatalog.beginner.lessons.count)
        let sizes = trail.sections.map(\.checkpoints.count)
        #expect(sizes.max()! - sizes.min()! <= 1, "\(sizes)")
        #expect(trail.checkpoints.first?.id == "course-10")
        #expect(trail.checkpoints.last?.id == "course-100")
        #expect(trail.checkpoints.map(\.index) == Array(0..<trail.checkpoints.count))
        #expect(Set(trail.checkpoints.flatMap(\.pointIDs)) == Set(GrammarCatalog.beginner.points.map(\.id)))
    }
    #endif

    @Test func officialLevelIsRegionInGroupsOfAboutFive() {
        let catalog = GrammarCatalog.official
        let trail = Trail(catalog: catalog)
        for section in trail.sections {
            let level = section.region.rawValue + 1
            let points = section.checkpoints.flatMap(\.pointIDs).compactMap(catalog.point)
            #expect(points.allSatisfy { $0.official?.level == level }, "\(section.region)")
            #expect(section.checkpoints.allSatisfy { (1...Trail.officialGroupSize + 1).contains($0.pointIDs.count) })
        }
        #expect(Set(trail.checkpoints.flatMap(\.pointIDs)) == Set(catalog.points.map(\.id)))
        #expect(Set(trail.checkpoints.map(\.id)).count == trail.checkpoints.count)
    }

    @Test func evenGroupsDifferByAtMostOne() {
        #expect(Trail.evenGroups(Array(1...12), size: 5).map(\.count) == [4, 4, 4])
        #expect(Trail.evenGroups(Array(1...5), size: 5).map(\.count) == [5])
        #expect(Trail.evenGroups([Int](), size: 5).isEmpty)
    }

    @Test func checkpointsOpenInOrderWhenEveryPointIsKnown() {
        let trail = Trail(catalog: .of(GrammarSource.allCases[0]))
        let first = trail.checkpoints[0], second = trail.checkpoints[1]
        var states = trail.states(known: [])
        #expect(states[first.id] == .current && states[second.id] == .locked)

        // Knowing a later lesson doesn't skip ahead.
        states = trail.states(known: Set(second.markIDs))
        #expect(states[first.id] == .current && states[second.id] == .locked)

        states = trail.states(known: Set(first.markIDs))
        #expect(states[first.id] == .done && states[second.id] == .current)
        #expect(trail.current(known: Set(first.markIDs))?.id == second.id)

        let everything = Set(trail.checkpoints.flatMap(\.markIDs))
        #expect(trail.current(known: everything) == nil)
        #expect(TrailRegion.allCases.allSatisfy { trail.isStamped($0, known: everything) })
        #expect(!trail.isStamped(.seoul, known: Set(first.markIDs)))
        #expect(trail.checkpoint(containing: first.pointIDs[0])?.id == first.id)
    }
}
