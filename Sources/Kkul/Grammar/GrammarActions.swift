import Foundation
import KkulKit
import SwiftData

/// Grammar marks (S-024), grammar cards (S-025), grammar in mined text (S-026), across both lists (S-027).
extension AppModel {
    static func catalog(_ source: GrammarSource) -> GrammarCatalog { GrammarCatalog.of(source) }
    static let grammarFinders: [GrammarSource: GrammarFinder] = Dictionary(uniqueKeysWithValues: GrammarSource.allCases.compactMap { source in
        (try? GrammarFinder(catalog: catalog(source))).map { (source, $0) }
    })

    /// The list an id belongs to: NIKL ids start with "nikl-".
    static func source(ofPoint id: String) -> GrammarSource {
        #if PRIVATE_COURSE
        id.hasPrefix("nikl-") ? .nikl : .course
        #else
        .nikl
        #endif
    }

    static func grammarPoint(_ id: String) -> GrammarPoint? { catalog(source(ofPoint: id)).point(id) }

    /// The list the current page shows, or nil off the grammar pages.
    var currentGrammarSource: GrammarSource? { page.grammarSource }

    func selectedGrammarPoint(_ source: GrammarSource) -> GrammarPoint? {
        grammarSelections[source].flatMap(Self.catalog(source).point)
    }

    func grammarMark(_ markID: String) -> GrammarMark? {
        try? container.mainContext.fetch(FetchDescriptor<GrammarMark>(predicate: #Predicate { $0.pointID == markID })).first
    }

    func grammarMark(for point: GrammarPoint) -> GrammarMark? { grammarMark(point.markID) }

    func mark(for point: GrammarPoint) -> GrammarMark {
        if let mark = grammarMark(point.markID) { return mark }
        let mark = GrammarMark(pointID: point.markID)
        container.mainContext.insert(mark)
        return mark
    }

    func setGrammarStatus(_ status: GrammarStatus, for points: [GrammarPoint]) {
        for point in points {
            let mark = mark(for: point)
            mark.grammarStatus = status
            mark.updatedAt = .now
        }
        logGrammar(status, markIDs: points.map(\.markID))
        try? container.mainContext.save()
    }

    func setGrammarStatus(_ status: GrammarStatus, for ids: [String]) {
        setGrammarStatus(status, for: ids.compactMap(Self.grammarPoint))
    }

    /// Marks the point the current grammar page shows (the Grammar menu's ⌘1–⌘3).
    func setSelectedGrammarStatus(_ status: GrammarStatus) {
        guard let source = currentGrammarSource, let point = selectedGrammarPoint(source) else { return }
        setGrammarStatus(status, for: [point])
    }

    func isInAnki(_ point: GrammarPoint) -> Bool { (grammarMark(for: point)?.ankiNoteID ?? 0) != 0 }

    /// Why Add to Anki is disabled for these points, or nil when it isn't.
    func grammarAddBlocker(_ points: [GrammarPoint]) -> String? {
        if isAddingGrammar { return "Adding to Anki…" }
        if !anki.state.isConnected { return "Open Anki to add grammar cards." }
        if points.allSatisfy(isInAnki) { return points.count == 1 ? "Already in Anki." : "All already in Anki." }
        return nil
    }

    func grammarAddBlocker(_ ids: [String]) -> String? { grammarAddBlocker(ids.compactMap(Self.grammarPoint)) }

    func addSelectedGrammarToAnki() {
        guard let source = currentGrammarSource, let point = selectedGrammarPoint(source) else { return }
        addGrammarToAnki([point])
    }

    func addGrammarToAnki(_ ids: [String]) { addGrammarToAnki(ids.compactMap(Self.grammarPoint)) }

    /// Adds grammar cards for the points not yet in Anki, into the Grammar deck.
    func addGrammarToAnki(_ points: [GrammarPoint]) {
        guard grammarAddBlocker(points) == nil else { return }
        // A point and its twin (an official item and the course point it's taught as) share one card.
        var seen = Set<String>()
        let toAdd = points.filter { !isInAnki($0) && seen.insert($0.markID).inserted }
        let deck = anki.grammarDeck, client = anki.client
        isAddingGrammar = true
        grammarSummary = nil
        Task {
            defer { isAddingGrammar = false }
            var added = 0, already = 0, failed: [String] = []
            do {
                for source in GrammarSource.allCases {
                    let group = toAdd.filter { Self.source(ofPoint: $0.id) == source }
                    guard !group.isEmpty else { continue }
                    let results = try await GrammarNoteType.add(group, catalog: Self.catalog(source), deck: deck, to: client)
                    for point in group {
                        switch results[point.id] {
                        case .success(let noteID):
                            mark(for: point).ankiNoteID = noteID
                            added += 1
                        case .failure(let error):
                            if error.localizedDescription.contains("duplicate") {
                                mark(for: point).ankiNoteID = -1 // in Anki already, id unknown
                                already += 1
                            } else {
                                failed.append(error.localizedDescription)
                            }
                        case nil: break
                        }
                    }
                }
                try? container.mainContext.save()
                var summary = added == 0 && already > 0 ? "Already in \(deck)."
                    : "Added \(added) grammar \(added == 1 ? "card" : "cards") to \(deck)."
                if let first = failed.first { summary += " \(failed.count) couldn't be added: \(first)" }
                grammarSummary = summary
            } catch {
                grammarSummary = "Unable to add grammar cards. \(error.localizedDescription)"
            }
        }
    }

    /// True when the point's card is in Anki. Kkul finds the note by its
    /// GrammarID when it doesn't know the note id (a card that was there before, id -1).
    func canRemoveFromAnki(_ point: GrammarPoint) -> Bool { isInAnki(point) }

    func removeSelectedGrammarFromAnki() {
        guard let source = currentGrammarSource, let point = selectedGrammarPoint(source), canRemoveFromAnki(point),
              anki.state.isConnected, !isAddingGrammar else { return }
        confirmsRemovingGrammar = true
    }

    /// Deletes the point's grammar card from Anki. Ask first: Anki can't undo it.
    func removeGrammarFromAnki(_ point: GrammarPoint) {
        guard canRemoveFromAnki(point), !isAddingGrammar else { return }
        let noteID = mark(for: point).ankiNoteID
        // Every point sharing this card: the point and its twin.
        let ids = GrammarSource.allCases.flatMap { Self.catalog($0).points }.filter { $0.markID == point.markID }.map(\.id)
        let deck = anki.grammarDeck, client = anki.client
        isAddingGrammar = true
        grammarSummary = nil
        Task {
            defer { isAddingGrammar = false }
            do {
                let notes = noteID > 0 ? [noteID] : try await client.findNotes(GrammarNoteType.search(ids: ids))
                guard !notes.isEmpty else {
                    grammarSummary = "This grammar is in Anki, but not as a Kkul card, so Kkul leaves it alone."
                    return
                }
                try await client.deleteNotes(notes)
                mark(for: point).ankiNoteID = 0
                try? container.mainContext.save()
                grammarSummary = "Removed the grammar card from \(deck)."
            } catch {
                grammarSummary = "Unable to remove the grammar card. \(error.localizedDescription)"
            }
        }
    }

    /// Opens a point on its lesson page, the checkpoint of the trail it belongs to.
    func showGrammar(_ id: String) {
        let source = Self.source(ofPoint: id)
        grammarSearches[source] = ""
        grammarSelections[source] = id
        trailPopovers[source] = nil
        openCheckpoints[source] = Self.trail(source).checkpoint(containing: id)?.id
        trailScrollRequests[source] = openCheckpoints[source]
        page = Page(source)
    }

    /// The grammar a session's text uses, by official level (S-026, S-027).
    func grammarMatches(for session: MiningSession) -> [GrammarFinder.Match] {
        if let cached = grammarCache[session.uid] { return cached }
        #if PRIVATE_COURSE
        // With the private course: its points in video order first, then the official items it doesn't teach.
        // Without it, the official list stands alone, twins included.
        let course = showsCourse ? Self.grammarFinders[.course]?.find(in: session.text) ?? [] : []
        let official = (Self.grammarFinders[.nikl]?.find(in: session.text) ?? []).filter { match in
            !showsCourse || Self.catalog(.nikl).point(match.pointID)?.sameAs == nil
        }
        let matches = course + official
        #else
        let matches = Self.grammarFinders[.nikl]?.find(in: session.text) ?? []
        #endif
        grammarCache[session.uid] = matches
        return matches
    }
}
