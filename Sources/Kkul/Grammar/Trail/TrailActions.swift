import Foundation
import KkulKit
import SwiftData

/// The grammar trail: checkpoints open in order as their points become Known.
extension AppModel {
    static let trails: [GrammarSource: Trail] = Dictionary(uniqueKeysWithValues: GrammarSource.allCases.map {
        ($0, Trail(catalog: catalog($0)))
    })

    static func trail(_ source: GrammarSource) -> Trail { trails[source] ?? Trail(catalog: catalog(source)) }

    /// The mark ids that are Known.
    func knownGrammar() -> Set<String> {
        let known = GrammarStatus.known.rawValue
        let marks = (try? container.mainContext.fetch(FetchDescriptor<GrammarMark>(predicate: #Predicate { $0.status == known }))) ?? []
        return Set(marks.map(\.pointID))
    }

    /// Opens a checkpoint's lesson page, on its first point unless one of its points is already selected.
    func openCheckpoint(_ id: String, source: GrammarSource) {
        guard let checkpoint = Self.trail(source).checkpoint(id) else { return }
        trailPopovers[source] = nil
        if !(grammarSelections[source].map(checkpoint.pointIDs.contains) ?? false), let first = checkpoint.pointIDs.first {
            grammarSelections[source] = first
        }
        openCheckpoints[source] = id
        // The trail behind the lesson shows where it is.
        trailScrollRequests[source] = id
    }

    /// Back from a lesson page to the trail, which scrolls to the lesson's checkpoint.
    func closeCheckpoint() {
        guard let source = currentGrammarSource, let id = openCheckpoints[source] else { return }
        openCheckpoints[source] = nil
        trailScrollRequests[source] = id
    }

    /// Scrolls the trail to a checkpoint and pops up its card.
    func revealCheckpoint(_ id: String, source: GrammarSource) {
        grammarSearches[source] = ""
        openCheckpoints[source] = nil
        trailScrollRequests[source] = id
        trailPopovers[source] = id
    }

    /// Scrolls the trail to where Kkul stands (the last checkpoint once the trail is done).
    func showCurrentCheckpoint() {
        guard let source = currentGrammarSource else { return }
        let trail = Self.trail(source)
        guard let id = (trail.current(known: knownGrammar()) ?? trail.checkpoints.last)?.id else { return }
        openCheckpoints[source] = nil
        trailScrollRequests[source] = id
    }
}
