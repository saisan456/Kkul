import AppKit
import KkulKit
import SwiftUI

/// Kkul walking on. When the checkpoint he stood on is done, he hops along the trail to the
/// next one: the one he leaves flips to done as he steps off, and the next one waits, pressed and
/// empty, until he lands and its bubble pops up. When it was a region's last checkpoint, he hops
/// onto the region's stamp, which he presses with a thump, then the trail glides to the next
/// region and he hops in onto its first checkpoint. A click skips it; Reduce Motion skips it too.
struct TrailWalk: Equatable {
    enum Kind: Equatable {
        /// From checkpoint to checkpoint in one region.
        case along
        /// From the region's last checkpoints onto its stamp.
        case toStamp
        /// Into a new region from the top of its trail, onto a checkpoint.
        case enter
    }

    let id = UUID()
    let kind: Kind
    let region: TrailRegion
    /// The first checkpoint on his way (its index in the region), and the one he lands on (none
    /// when he ends on the stamp).
    let first: Int
    let to: Int?
    /// Gaps he hops across.
    let steps: Int
    let start: Date
    /// Seconds after the journey's first walk began: a snapshot holds the whole journey at one moment.
    let delay: TimeInterval

    typealias Beat = Motion.Beat
    /// Two hops per gap.
    static let hopsPerStep = 2

    /// How long he stands on a stamp he just pressed before he moves on.
    var hold: TimeInterval { kind == .toStamp ? Beat.stampHold : 0 }
    var duration: TimeInterval { lands + Beat.walkLand + hold }
    /// When he steps off waypoint `index` (0 is where he starts).
    func leaves(_ index: Int) -> TimeInterval { Beat.walkCrouch + Double(index * Self.hopsPerStep) * Beat.walkHop }
    var lands: TimeInterval { leaves(steps) }

    /// The waypoint a checkpoint is on his way, if it is.
    func waypoint(ofCheckpoint index: Int) -> Int? {
        switch kind {
        case .along, .toStamp: index >= first && index - first <= steps ? index - first : nil
        case .enter: index >= first && index <= (to ?? first) ? index - first + 1 : nil
        }
    }

    /// Where Kkul is at `t` seconds in, along `points` (his center over each waypoint), how
    /// much he squashes (below 1 squat, above 1 stretched), his lean in degrees, and how much
    /// of him shows (he fades in entering a region and out leaving its stamp).
    func pose(at t: TimeInterval, along points: [CGPoint]) -> (point: CGPoint, squash: CGFloat, lean: Double, opacity: Double) {
        guard let first = points.first, let last = points.last else { return (.zero, 1, 0, 0) }
        let fadeIn = kind == .enter ? min(1, max(0, t) / Beat.walkCrouch) : 1
        if t <= Beat.walkCrouch {
            return (first, 1 - 0.1 * sin(.pi * max(0, t) / Beat.walkCrouch), 0, fadeIn)
        }
        if t >= lands {
            // On a stamp he comes down harder: the thump.
            let s = min(1, (t - lands) / Beat.walkLand)
            let fadeOut = kind == .toStamp ? min(1, max(0, duration - t) / Beat.walkCrouch) : 1
            return (last, 1 - (kind == .toStamp ? 0.24 : 0.14) * sin(.pi * s), 0, fadeOut)
        }
        let hop = (t - Beat.walkCrouch) / Beat.walkHop
        let k = min(Int(hop), steps * Self.hopsPerStep - 1)
        let f = hop - Double(k)
        let step = k / Self.hopsPerStep
        let a = points[min(step, points.count - 1)], b = points[min(step + 1, points.count - 1)]
        let along = (Double(k % Self.hopsPerStep) + f) / Double(Self.hopsPerStep)
        let x = a.x + (b.x - a.x) * along
        let y = a.y + (b.y - a.y) * along - 22 * sin(.pi * f)
        return (CGPoint(x: x, y: y), 1 + 0.08 * sin(.pi * f), b.x > a.x ? 6 : b.x < a.x ? -6 : 0, fadeIn)
    }
}

extension AppModel {
    /// Where Kkul stands once the whole trail is done (on Jeju's stamp, then off the trail).
    static let trailDone = "done"

    /// Called whenever the trail is on screen: if Kkul's checkpoint moved on since he was last
    /// seen, he walks there, across a region's stamp if he finished it. His first look, Reduce
    /// Motion, and jumps of more than one region just put him there.
    func noteKkul(at id: String?, source: GrammarSource) {
        let now = id ?? Self.trailDone
        let was = trailKkulAt[source]
        guard was != now else { return }
        trailKkulAt[source] = now
        let trail = Self.trail(source)
        func place(_ id: String) -> (section: Int, index: Int)? {
            for (s, section) in trail.sections.enumerated() {
                if let i = section.checkpoints.firstIndex(where: { $0.id == id }) { return (s, i) }
            }
            return nil
        }
        guard let was, !Motion.reduceMotion, let a = place(was) else { return }
        let b = id.flatMap(place)
        let journeyStart = Date.now.addingTimeInterval(Motion.Beat.walkWait)
        var walks: [TrailWalk] = []
        var announcement = ""
        if let b, b.section == a.section, b.index > a.index {
            let first = max(a.index, b.index - 3)
            let checkpoint = trail.sections[b.section].checkpoints[b.index]
            walks = [TrailWalk(kind: .along, region: checkpoint.region, first: first, to: b.index, steps: b.index - first,
                               start: journeyStart, delay: 0)]
            announcement = "Kkul walked on to \(checkpoint.subtitle)"
        } else if b.map({ $0.section == a.section + 1 }) ?? (a.section == trail.sections.count - 1) {
            let section = trail.sections[a.section]
            let first = max(a.index, section.checkpoints.count - 2)
            let stamp = TrailWalk(kind: .toStamp, region: section.region, first: first, to: nil,
                                  steps: section.checkpoints.count - first, start: journeyStart, delay: 0)
            walks = [stamp]
            announcement = "Kkul earned the \(section.region.name) stamp"
            if let b {
                let next = trail.sections[b.section]
                let first = max(0, b.index - 2)
                let delay = stamp.duration + Motion.Beat.regionGlide
                walks.append(TrailWalk(kind: .enter, region: next.region, first: first, to: b.index, steps: b.index - first + 1,
                                       start: journeyStart.addingTimeInterval(delay), delay: delay))
                announcement += " and walked on to \(next.region.name)"
                let target = next.checkpoints[b.index].id, journey = stamp.id
                // Once he has pressed the stamp, the trail glides down to the next region.
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(Motion.Beat.walkWait + stamp.duration))
                    if trailWalks[source]?.first?.id == journey, trailWalkFreeze == nil { trailScrollRequests[source] = target }
                }
            }
        }
        guard let last = walks.last else { return }
        trailWalks[source] = walks
        AccessibilityNotification.Announcement(announcement).post()
        let journey = walks[0].id
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(Motion.Beat.walkWait + last.delay + last.duration + Motion.Beat.pop))
            if trailWalks[source]?.first?.id == journey, trailWalkFreeze == nil { trailWalks[source] = nil }
        }
    }

    /// Jumps a walk to its end, with the trail on where Kkul now stands.
    func skipWalk(_ source: GrammarSource) {
        guard trailWalks[source] != nil else { return }
        trailWalks[source] = nil
        if let id = Self.trail(source).current(known: knownGrammar())?.id { trailScrollRequests[source] = id }
    }
}
