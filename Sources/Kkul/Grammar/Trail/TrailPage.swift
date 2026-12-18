import KkulKit
import SwiftData
import SwiftUI

/// The grammar trail: one long scroll from Seoul to Jeju, each region's scene with its
/// checkpoints winding down its ground, and Kkul standing on the current one.
struct TrailPage: View {
    @Environment(AppModel.self) private var model
    @Query private var marks: [GrammarMark]
    let source: GrammarSource

    @State private var position = ScrollPosition(edge: .top)
    @State private var viewportHeight: CGFloat = 0
    @State private var placedKkul = false
    /// A scroll asked for before the window was measured: the first look goes there instead of to Kkul.
    @State private var pendingScroll: String?

    var body: some View {
        let trail = AppModel.trail(source)
        let known = Set(marks.lazy.filter { $0.grammarStatus == .known }.map(\.pointID))
        let states = trail.states(known: known)
        let current = trail.current(known: known)?.id
        let onScreen = model.page.grammarSource == source && model.openCheckpoints[source] == nil
        ScrollView {
            LazyVStack(spacing: Space.section) {
                ForEach(trail.sections) { section in
                    TrailRegionView(section: section, states: states, known: known, source: source,
                                    stamped: trail.isStamped(section.region, known: known),
                                    walk: model.trailWalks[source]?.first { $0.region == section.region })
                        // The course switch sits in the first scene's corner, across from its name.
                        .overlay(alignment: .topTrailing) {
                            if section.id == trail.sections.first?.id {
                                GrammarSourceSwitch(source: source,
                                                    known: AppModel.catalog(source).points.filter { known.contains($0.markID) }.count,
                                                    total: AppModel.catalog(source).points.count)
                                    .padding(Space.lg)
                            }
                        }
                }
            }
            .padding(.vertical, Space.xxl)
            .frame(maxWidth: .infinity)
        }
        .scrollPosition($position)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportHeight = $0 }
        // First look: Kkul in the middle of the window, where the learner left off.
        .onChange(of: viewportHeight > 0) { _, ready in
            guard ready, !placedKkul else { return }
            placedKkul = true
            if let id = pendingScroll ?? trail.current(known: known)?.id ?? trail.checkpoints.last?.id { scroll(to: id, in: trail, animated: false) }
            pendingScroll = nil
        }
        .onChange(of: model.trailScrollRequests[source], initial: true) { _, id in
            guard let id else { return }
            model.trailScrollRequests[source] = nil
            if placedKkul { scroll(to: id, in: trail, animated: true) } else { pendingScroll = id }
        }
        // Kkul walks on when the trail comes into view after his checkpoint is done.
        .onChange(of: "\(current ?? "")|\(onScreen)", initial: true) {
            if onScreen { model.noteKkul(at: current, source: source) }
        }
        .background(Surface.canvas)
    }

    /// Centers a checkpoint in the window. Every region's height is known up front, so this
    /// works for regions the lazy stack hasn't built yet. An id that isn't a checkpoint goes to the top.
    private func scroll(to id: String, in trail: Trail, animated: Bool) {
        guard trail.checkpoint(id) != nil else { return position.scrollTo(edge: .top) }
        var y = Space.xxl
        let states = trail.states(known: Set(marks.lazy.filter { $0.grammarStatus == .known }.map(\.pointID)))
        for section in trail.sections {
            let kkul = section.checkpoints.firstIndex { states[$0.id] == .current }
            if let index = section.checkpoints.firstIndex(where: { $0.id == id }) {
                y += TrailGeometry.center(index, kkul: kkul).y
                break
            }
            y += TrailGeometry.height(for: section.checkpoints.count, kkul: kkul) + Space.section
        }
        let target = max(0, y - viewportHeight / 2)
        if animated && !Motion.reduceMotion {
            withAnimation(Motion.glide) { position.scrollTo(y: target) }
        } else {
            position.scrollTo(y: target)
        }
    }
}

/// One region: its scene and ground, its checkpoints, and its stamp at the end.
private struct TrailRegionView: View {
    let section: Trail.Section
    let states: [String: TrailState]
    let known: Set<String>
    let source: GrammarSource
    let stamped: Bool
    let walk: TrailWalk?

    var body: some View {
        let count = section.checkpoints.count
        let kkul = section.checkpoints.firstIndex { states[$0.id] == .current }
        let height = TrailGeometry.height(for: count, kkul: kkul)
        let art = TrailImages.width(section.region)
        // Wide art fills the window and crops at its sides; the trail column stays centered on it.
        Color.clear
            .frame(maxWidth: art)
            .frame(height: height)
            .overlay {
                ZStack {
                    TrailBackdrop(region: section.region, strips: TrailGeometry.strips(for: count, kkul: kkul))
                    TimelineView(.animation(paused: walk == nil || model.trailWalkFreeze != nil)) { timeline in
                        column(count: count, kkul: kkul, height: height, t: walk.map { elapsed($0, at: timeline.date) })
                    }
                }
                .frame(width: art, height: height)
            }
            .overlay(alignment: .topLeading) {
                RegionLabel(region: section.region, done: section.checkpoints.filter { states[$0.id] == .done }.count, total: count)
                    .padding(Space.lg)
            }
            .clipShape(.rect(cornerRadius: Radius.lg))
    }

    @Environment(AppModel.self) private var model

    /// Seconds into a walk (a snapshot holds the journey still at one moment).
    private func elapsed(_ walk: TrailWalk, at date: Date) -> TimeInterval {
        if let freeze = model.trailWalkFreeze { return freeze - walk.delay }
        return date.timeIntervalSince(walk.start)
    }

    /// How a checkpoint looks at `t` seconds into the walk: the ones he passes stay pressed
    /// until he steps off and then pop to done; the one he's headed for waits empty.
    private func look(_ index: Int, state: TrailState, t: TimeInterval?) -> TrailCheckpointButton.Look {
        guard let walk, let t, let waypoint = walk.waypoint(ofCheckpoint: index) else { return TrailCheckpointButton.Look(state) }
        if index == walk.to {
            let point = section.checkpoints[index]
            let progress = Double(point.markIDs.filter(known.contains).count) / Double(max(point.markIDs.count, 1))
            // He lands, squashes, and only then stands on it with his bubble popping up.
            let settled = walk.lands + Motion.Beat.walkLand
            if t < settled { return .pressed(progress) }
            return .current(bubble: min(1, (t - settled) / Motion.Beat.pop))
        }
        let leaves = walk.leaves(waypoint)
        if t < leaves { return .pressed(1) }
        return .done(pop: min(1, (t - leaves) / Motion.Beat.pop))
    }

    /// Kkul's center over each waypoint of a walk.
    private func waypoints(_ walk: TrailWalk, count: Int, kkul: Int?) -> [CGPoint] {
        func standing(_ c: CGPoint, on stamp: Bool = false) -> CGPoint {
            CGPoint(x: c.x + TrailKkul.standing.x, y: c.y + (stamp ? TrailKkul.standingOnStamp.y : TrailKkul.standing.y))
        }
        switch walk.kind {
        case .along:
            return (walk.first...(walk.first + walk.steps)).map { standing(TrailGeometry.center($0, kkul: kkul)) }
        case .toStamp:
            return (walk.first..<count).map { standing(TrailGeometry.center($0, kkul: kkul)) }
                + [standing(TrailGeometry.stampCenter(after: count, kkul: kkul), on: true)]
        case .enter:
            // He comes in from the top of the region's trail, a gap above its first checkpoint.
            let top = TrailGeometry.center(0, kkul: kkul)
            return [standing(CGPoint(x: TrailGeometry.width / 2, y: top.y - TrailGeometry.step))]
                + (walk.first...(walk.to ?? walk.first)).map { standing(TrailGeometry.center($0, kkul: kkul)) }
        }
    }

    /// The checkpoints and the stamp, in the boards' own 680-wide coordinates.
    private func column(count: Int, kkul: Int?, height: CGFloat, t: TimeInterval?) -> some View {
        let stamp = TrailGeometry.stampCenter(after: count, kkul: kkul)
        // On his way to the stamp it waits unearned. He lands on it with a thump and a honey ring,
        // and it turns honey as he hops off (honey Kkul on a honey stamp would vanish).
        let pressing = walk?.kind == .toStamp ? t.map { $0 - (walk?.lands ?? 0) } : nil
        let turns = Motion.Beat.walkLand + Motion.Beat.stampHold - Motion.Beat.walkCrouch
        let stampDone = stamped && (pressing.map { $0 >= turns } ?? true)
        return ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(Array(section.checkpoints.enumerated()), id: \.element.id) { index, checkpoint in
                let state = states[checkpoint.id] ?? .locked
                let center = TrailGeometry.center(index, kkul: kkul)
                let look = look(index, state: state, t: t)
                TrailCheckpointButton(checkpoint: checkpoint, state: state, look: look,
                                      known: checkpoint.markIDs.filter(known.contains).count, source: source)
                    // A pressed checkpoint's view holds Kkul and his bubble above the cylinder.
                    .position(x: center.x, y: look.isPressed // grid: ok board coordinates
                              ? center.y + CurrentCheckpointShape.size.height / 2 - CurrentCheckpointShape.center.y : center.y)
                    .zIndex(look.isPressed ? 1 : 0)
            }
            if let pressing, pressing >= 0, pressing < Motion.Beat.ripple {
                // The thump: a honey ring rippling out from the stamp.
                let r = pressing / Motion.Beat.ripple
                Ellipse()
                    .stroke(TrailPalette.honeyTop, lineWidth: 4 * (1 - r) + 1)
                    .frame(width: 88 * (1 + 1.2 * r), height: 74 * (1 + 1.2 * r)) // grid: ok board drawing, the stamp's own size
                    .opacity(1 - r)
                    .position(x: stamp.x, y: stamp.y + 6) // grid: ok board coordinates
                    .allowsHitTesting(false)
            }
            CheckpointShape(look: stampDone ? .stampDone : .stampLocked)
                .scaleEffect(pressing.map { p in
                    // Squashed under the thump, then a pop as it turns honey.
                    if p >= turns { return 1 + 0.14 * sin(.pi * min(1, (p - turns) / Motion.Beat.pop)) }
                    if p >= 0 { return 1 - 0.06 * sin(.pi * min(1, p / Motion.Beat.walkLand)) }
                    return 1
                } ?? 1)
                .position(stamp) // grid: ok board coordinates
                .help(stamped ? "\(section.region.name) stamp, earned" : "Finish every checkpoint in \(section.region.name) to earn its stamp")
                .accessibilityElement()
                .accessibilityLabel(stamped ? "\(section.region.name) stamp, earned" : "\(section.region.name) stamp, not earned yet")
            if let walk, let t, t < walk.duration, walk.kind != .enter || t >= 0 {
                let pose = walk.pose(at: t, along: waypoints(walk, count: count, kkul: kkul))
                TrailKkul()
                    .frame(width: TrailKkul.size, height: TrailKkul.size)
                    .scaleEffect(x: 2 - pose.squash, y: pose.squash, anchor: .bottom)
                    .rotationEffect(.degrees(pose.lean), anchor: .bottom)
                    .opacity(pose.opacity)
                    .position(pose.point) // grid: ok board coordinates
                    .zIndex(2)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: TrailGeometry.width, height: height, alignment: .topLeading)
        // A click anywhere skips the walk.
        .overlay {
            if walk != nil {
                Color.clear.contentShape(.rect)
                    .onTapGesture { model.skipWalk(source) }
                    .accessibilityHidden(true)
            }
        }
    }
}

/// The region's name and how many of its checkpoints are done, in the scene's corner.
private struct RegionLabel: View {
    let region: TrailRegion
    let done: Int
    let total: Int

    var body: some View {
        HStack(spacing: Space.sm) {
            Text(region.name).font(.headline)
            Text("\(done) of \(total)").font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(.horizontal, Space.md)
        .padding(.vertical, Space.xs)
        .background(Surface.card, in: .capsule)
        .elevation(.floating)
        .accessibilityElement(children: .combine)
    }
}

/// A checkpoint you can click: its card pops up beside it.
private struct TrailCheckpointButton: View {
    /// What the checkpoint shows: its state, or a moment of Kkul's walk.
    enum Look: Equatable {
        case done(pop: Double), locked, current(bubble: Double), pressed(Double)

        init(_ state: TrailState) {
            switch state {
            case .done: self = .done(pop: 1)
            case .locked: self = .locked
            case .current: self = .current(bubble: 1)
            }
        }

        /// Drawn as the pressed cylinder (CurrentCheckpointShape), which sits lower in its frame.
        var isPressed: Bool {
            switch self {
            case .current, .pressed: true
            case .done, .locked: false
            }
        }
    }

    @Environment(AppModel.self) private var model
    let checkpoint: TrailCheckpoint
    let state: TrailState
    let look: Look
    let known: Int
    let source: GrammarSource

    var body: some View {
        let shown = Binding(get: { model.trailPopovers[source] == checkpoint.id },
                            set: { if !$0, model.trailPopovers[source] == checkpoint.id { model.trailPopovers[source] = nil } })
        Button { model.trailPopovers[source] = checkpoint.id } label: {
            switch look {
            case .done(let pop):
                // Popping to done as Kkul steps off: up a little and back.
                CheckpointShape(look: .done).scaleEffect(1 + 0.14 * sin(.pi * pop))
            case .locked: CheckpointShape(look: .locked)
            case .current(let bubble):
                CurrentCheckpointShape(progress: Double(known) / Double(max(checkpoint.markIDs.count, 1)),
                                       label: known > 0 ? "Continue" : "Start", bubble: bubble)
            case .pressed(let progress):
                CurrentCheckpointShape(progress: progress, label: "", showsKkul: false, bubble: 0)
            }
        }
        .buttonStyle(.plain)
        .contentShape(.rect)
        .help("\(checkpoint.subtitle) · \(checkpoint.title)")
        .accessibilityLabel("\(checkpoint.subtitle), \(checkpoint.title), \(stateName)")
        .id(checkpoint.id)
        .popover(isPresented: shown, arrowEdge: .trailing) {
            CheckpointCard(checkpoint: checkpoint, state: state, source: source)
        }
    }

    private var stateName: String {
        switch state {
        case .done: "done"
        case .current: "you are here"
        case .locked: "locked"
        }
    }
}

/// The card a checkpoint pops up: the lesson, its points, and the way in.
private struct CheckpointCard: View {
    @Environment(AppModel.self) private var model
    @Query private var marks: [GrammarMark]
    let checkpoint: TrailCheckpoint
    let state: TrailState
    let source: GrammarSource

    var body: some View {
        let statuses = Dictionary(marks.map { ($0.pointID, $0.grammarStatus) }, uniquingKeysWith: { a, _ in a })
        let points = checkpoint.pointIDs.compactMap(AppModel.catalog(source).point)
        let known = points.filter { statuses[$0.markID] == .known }.count
        VStack(alignment: .leading, spacing: Space.md) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(checkpoint.subtitle).font(.subheadline).foregroundStyle(.secondary)
                Text(checkpoint.title).font(.title3.weight(.semibold))
            }
            VStack(alignment: .leading, spacing: Space.sm) {
                ForEach(points) { point in
                    HStack(spacing: Space.sm) {
                        GrammarMarkIcon(status: statuses[point.markID] ?? .new)
                        Text(point.official?.form ?? point.title).lineLimit(1).truncationMode(.tail)
                    }
                }
            }
            KnownCounter(known: known, total: points.count)
            if state == .locked {
                Label(lockedMessage(known: Set(marks.filter { $0.grammarStatus == .known }.map(\.pointID))), systemImage: "lock")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Button(state == .done ? "Review Lesson" : known > 0 ? "Continue Lesson" : "Start Lesson") {
                    model.openCheckpoint(checkpoint.id, source: source)
                }
                .buttonStyle(.honeyProminent)
                .keyboardShortcut(.defaultAction)
                .help("Open this lesson's grammar points (↩)")
            }
        }
        .padding(Space.lg)
        .frame(width: Self.width, alignment: .leading)
    }

    /// Points at the lesson that holds it up: the one Kkul stands on.
    private func lockedMessage(known: Set<String>) -> String {
        let trail = AppModel.trail(source)
        guard let current = trail.current(known: known) else { return "Opens once the checkpoints before it are done." }
        return current.index == checkpoint.index - 1
            ? "Opens when every point in “\(current.title)” is Known."
            : "Opens once the checkpoints before it are done, starting with “\(current.title)”."
    }

    private static let width: CGFloat = 300
}
