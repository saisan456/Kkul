import AppKit
import KkulKit
import SwiftUI

/// The daily grids (S-029): a year of days as a honeycomb, one grid per category.
/// Change category with the ‹ › buttons, the dots, a two-finger swipe, ← → while
/// the card has focus, or VoiceOver's adjust gesture. Hover a day to see what you did.
struct ActivityGridCard: View {
    let stats: StudyStats
    @Binding var category: StatsCategory
    /// +1 when moving to the next category, -1 to the previous: the side the new grid slides in from.
    @State private var direction = 1
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            header
            HStack(spacing: Space.sm) {
                StepButton(direction: -1, category: category.step(-1)) { go(-1) }
                ZStack {
                    HoneycombGrid(stats: stats, category: category)
                        .id(category)
                        .transition(slide)
                }
                .clipped()
                .onHorizontalSwipe { go($0) }
                StepButton(direction: 1, category: category.step(1)) { go(1) }
            }
            footer
        }
        .padding(Space.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .contentShape(.focusEffect, .rounded(Radius.md))
        .focusable()
        .focused($isFocused)
        .onKeyPress(.leftArrow) { go(-1); return .handled }
        .onKeyPress(.rightArrow) { go(1); return .handled }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Daily grid")
        .accessibilityValue("\(category.title), \(summary)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: go(1)
            case .decrement: go(-1)
            @unknown default: break
            }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
            Label(category.title, systemImage: category.symbol)
                .font(.headline)
                .labelStyle(StatsIconLabelStyle())
                .contentTransition(.opacity)
            Spacer(minLength: Space.sm)
            Text(summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    private var footer: some View {
        let (current, best) = stats.streak(category)
        return HStack(spacing: Space.md) {
            Text("Streak **\(current == 1 ? "1 day" : "\(current) days")** · Best \(best)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Spacer(minLength: Space.sm)
            CategoryDots(category: category) { pick($0) }
            Spacer(minLength: Space.sm)
            HeatLegend()
        }
    }

    private var summary: String {
        let total = stats.total(category).formatted()
        switch category {
        case .activity: return "\(total) active days in the last year"
        case .mined: return "\(total) texts mined in the last year"
        case .added: return "\(total) words added in the last year"
        case .grammar: return "\(total) grammar marks in the last year"
        }
    }

    private var slide: AnyTransition {
        guard !Motion.reduceMotion else { return .opacity }
        return .asymmetric(insertion: .move(edge: direction > 0 ? .trailing : .leading).combined(with: .opacity),
                           removal: .opacity)
    }

    private func go(_ offset: Int) {
        direction = offset
        withAnimation(Motion.slide) { category = category.step(offset) }
    }

    private func pick(_ next: StatsCategory) {
        guard next != category else { return }
        direction = next.rawValue > category.rawValue ? 1 : -1
        withAnimation(Motion.slide) { category = next }
    }
}

extension StatsCategory {
    var symbol: String {
        switch self {
        case .activity: "flame"
        case .mined: "text.magnifyingglass"
        case .added: "rectangle.stack.badge.plus"
        case .grammar: "text.book.closed"
        }
    }
}

/// An icon in honey ink before a card's title.
struct StatsIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Space.xs + Space.xs / 2) {
            configuration.icon.foregroundStyle(Palette.accentText)
            configuration.title
        }
    }
}

/// ‹ or › beside the grid.
private struct StepButton: View {
    let direction: Int
    let category: StatsCategory
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: direction < 0 ? "chevron.left" : "chevron.right")
                .font(.body.weight(.semibold))
                .frame(width: Layout.buttonHeight, height: Layout.buttonHeight)
                .contentShape(Circle())
        }
        .buttonStyle(StepButtonStyle())
        .accessibilityLabel(direction < 0 ? "Previous grid" : "Next grid")
        .help("Show \(category.title)")
    }
}

private struct StepButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .background(Circle().fill(hovering || configuration.isPressed ? Surface.hairline : Surface.hover))
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .onHover { hovering = $0 }
            .animation(Motion.hover, value: hovering)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

/// One dot per category; the current one is a wide honey capsule.
private struct CategoryDots: View {
    let category: StatsCategory
    let pick: (StatsCategory) -> Void

    var body: some View {
        HStack(spacing: Space.xs + Space.xs / 2) {
            ForEach(StatsCategory.allCases) { item in
                Button { pick(item) } label: {
                    Capsule()
                        .fill(item == category ? Palette.accent : Surface.hairline)
                        .frame(width: item == category ? Layout.dot * 2 : Layout.dot * 0.75, height: Layout.dot * 0.75)
                        .padding(.vertical, Space.xs)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(item == category ? .isSelected : [])
                .help(item.title)
            }
        }
        .animation(Motion.ui, value: category)
    }
}

/// Less ⬡⬡⬡⬡⬡ More.
private struct HeatLegend: View {
    var body: some View {
        HStack(spacing: Space.xs / 2) {
            Text("Less")
            ForEach(0...4, id: \.self) { level in
                Hexagon(cornerRadius: 1.5) // grid: ok corner rounding, not layout
                    .fill(level == 0 ? Surface.heatEmpty : Surface.heat(level))
                    .frame(width: Layout.dot * 1.25, height: Layout.dot * 1.25)
            }
            Text("More")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }
}

/// The year as a honeycomb: one hexagon per day, weeks as columns, drawn in one pass.
private struct HoneycombGrid: View {
    let stats: StudyStats
    let category: StatsCategory
    @Environment(AppModel.self) private var model
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var hovered: Int?
    /// The width it's given, so its height follows the cells when they shrink.
    @State private var width: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let layout = HoneycombLayout(width: proxy.size.width, days: stats.days.count)
            Canvas { context, _ in draw(in: context, layout: layout) }
                // In an overlay, the day's label can never resize or move the grid.
                .overlay(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        Color.clear
                        if let hovered, stats.days.indices.contains(hovered) {
                            bubble(for: hovered, layout: layout, width: proxy.size.width)
                        }
                    }
                }
            .frame(width: proxy.size.width, height: layout.height, alignment: .topLeading)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let point): hovered = layout.day(at: point, count: stats.days.count)
                case .ended: hovered = nil
                }
            }
            .animation(Motion.hover, value: hovered)
            .onChange(of: model.statsPreviewsDay, initial: true) { _, day in if Snapshot.isRunning { hovered = day } }
        }
        .frame(height: width > 0 ? HoneycombLayout(width: width, days: stats.days.count).height
                                  : HoneycombLayout.height(forRadius: Layout.honeycombCell))
        .frame(maxWidth: HoneycombLayout.width(forRadius: Layout.honeycombCell, days: stats.days.count))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    /// The day's label above its cell, or below it on the top rows where there's no room
    /// above, kept inside the grid's edges.
    private func bubble(for index: Int, layout: HoneycombLayout, width: CGFloat) -> some View {
        let anchor = layout.center(index)
        let above = anchor.y - layout.radius - Space.xs - DayBubble.height >= 0
        let x = anchor.x
        let y = above ? anchor.y - layout.radius - Space.xs : anchor.y + layout.radius + Space.xs
        return DayBubble(day: stats.days[index])
            .fixedSize()
            .alignmentGuide(.leading) { d in -min(max(x - d.width / 2, 0), max(width - d.width, 0)) }
            .alignmentGuide(.top) { d in above ? d[.bottom] - y : -y }
            .allowsHitTesting(false)
            .transition(.opacity)
    }

    private func draw(in context: GraphicsContext, layout: HoneycombLayout) {
        let outline = contrast == .increased
        for (index, day) in stats.days.enumerated() {
            let shade = day.shade(category)
            let path = Hexagon.path(center: layout.center(index), radius: layout.radius - layout.gap, cornerRadius: layout.radius * 0.28)
            context.fill(path, with: .color(shade == 0 ? Surface.heatEmpty : Surface.heat(shade)))
            if outline && shade == 0 {
                context.stroke(path, with: .color(Color(nsColor: .separatorColor)), lineWidth: 1)
            }
            if index == stats.days.count - 1 {
                context.stroke(path, with: .color(Palette.accentText), lineWidth: 1.5) // grid: ok stroke weight, not layout
            }
        }
        let labels = Font.caption2
        for (row, name) in weekdayLabels {
            context.draw(Text(name).font(labels).foregroundStyle(.secondary),
                         at: CGPoint(x: 0, y: layout.rowY(row)), anchor: .leading)
        }
        var lastMonth = -1
        for column in 0..<layout.columns {
            let index = column * 7
            guard stats.days.indices.contains(index) else { continue }
            let date = stats.days[index].date
            let month = stats.calendar.component(.month, from: date)
            defer { lastMonth = month }
            guard month != lastMonth, column < layout.columns - 2, column > 0 || stats.calendar.component(.day, from: date) <= 7 else { continue }
            context.draw(Text(date.formatted(.dateTime.month(.abbreviated))).font(labels).foregroundStyle(.secondary),
                         at: CGPoint(x: layout.columnX(column) - layout.radius, y: 0), anchor: .topLeading)
        }
    }

    /// Monday, Wednesday and Friday down the left edge, wherever the week starts.
    private var weekdayLabels: [(Int, String)] {
        let symbols = stats.calendar.shortWeekdaySymbols
        return [2, 4, 6].map { weekday in ((weekday - stats.calendar.firstWeekday + 7) % 7, symbols[weekday - 1]) }
    }
}

/// Where each day's hexagon sits: flat-top hexagons, weeks as columns, every other column
/// half a cell lower so the columns nest into a honeycomb.
private struct HoneycombLayout {
    static let gutter: CGFloat = 28
    static let top: CGFloat = 16
    let radius: CGFloat
    let columns: Int
    var gap: CGFloat { max(0.6, radius * 0.1) }
    var rowHeight: CGFloat { radius * 3.0.squareRoot() }
    /// Rounded up to the 4 pt grid, so the cards below stay on it when the cells shrink.
    var height: CGFloat { Self.onGrid(Self.top + rowHeight * 7.5) }

    init(width: CGFloat, days: Int) {
        columns = (days + 6) / 7
        radius = min(Layout.honeycombCell, (width - Self.gutter) / (1.5 * CGFloat(columns) + 0.5))
    }

    static func height(forRadius radius: CGFloat) -> CGFloat { onGrid(top + radius * 3.0.squareRoot() * 7.5) }
    static func onGrid(_ value: CGFloat) -> CGFloat { (value / Space.xs).rounded(.up) * Space.xs }
    static func width(forRadius radius: CGFloat, days: Int) -> CGFloat {
        gutter + radius * (1.5 * CGFloat((days + 6) / 7) + 0.5)
    }

    func columnX(_ column: Int) -> CGFloat { Self.gutter + radius + CGFloat(column) * radius * 1.5 }
    func rowY(_ row: Int) -> CGFloat { Self.top + rowHeight / 2 + CGFloat(row) * rowHeight }

    func center(_ index: Int) -> CGPoint {
        let column = index / 7, row = index % 7
        return CGPoint(x: columnX(column), y: rowY(row) + (column.isMultiple(of: 2) ? 0 : rowHeight / 2))
    }

    /// The day under a point, or nil off the grid.
    func day(at point: CGPoint, count: Int) -> Int? {
        let column = Int(((point.x - Self.gutter - radius) / (radius * 1.5)).rounded())
        guard column >= 0, column < columns else { return nil }
        let shift = column.isMultiple(of: 2) ? 0 : rowHeight / 2
        let row = Int(((point.y - Self.top - rowHeight / 2 - shift) / rowHeight).rounded())
        guard (0..<7).contains(row) else { return nil }
        let index = column * 7 + row
        guard index < count else { return nil }
        let center = center(index)
        return hypot(point.x - center.x, point.y - center.y) <= radius ? index : nil
    }
}

/// "Sat 14 Mar" and what you did.
private struct DayBubble: View {
    let day: StudyDay
    /// About how tall it is, to tell whether it fits above a cell.
    static let height: CGFloat = 36

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(day.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                .font(.caption.weight(.semibold))
            Text(detail).font(.caption)
        }
        .padding(.horizontal, Space.sm)
        .padding(.vertical, Space.xs + Space.xs / 2)
        .background(Surface.hero, in: .rounded(Radius.xs))
        .elevation(.floating)
    }

    private var detail: String {
        var parts: [String] = []
        if day.added > 0 { parts.append(day.added == 1 ? "1 word added" : "\(day.added) words added") }
        if day.mined > 0 { parts.append(day.mined == 1 ? "1 text mined" : "\(day.mined) texts mined") }
        if day.grammar > 0 { parts.append(day.grammar == 1 ? "1 grammar point" : "\(day.grammar) grammar points") }
        if day.reviewed > 0 { parts.append(day.reviewed == 1 ? "1 card reviewed" : "\(day.reviewed) cards reviewed") }
        return parts.isEmpty ? "Nothing yet" : parts.joined(separator: " · ")
    }
}

/// A flat-top hexagon with softly rounded corners, like a honeycomb cell.
struct Hexagon: Shape {
    var cornerRadius: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        Self.path(center: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width / 2, rect.height / 3.0.squareRoot()),
                  cornerRadius: cornerRadius)
    }

    static func path(center: CGPoint, radius: CGFloat, cornerRadius: CGFloat) -> Path {
        let corners = (0..<6).map { k -> CGPoint in
            let angle = Double(k) * .pi / 3
            return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
        }
        var path = Path()
        guard cornerRadius > 0 else {
            path.addLines(corners)
            path.closeSubpath()
            return path
        }
        let fraction = min(cornerRadius / radius, 0.5)
        for k in 0..<6 {
            let previous = corners[(k + 5) % 6], corner = corners[k], next = corners[(k + 1) % 6]
            let start = CGPoint(x: corner.x + (previous.x - corner.x) * fraction, y: corner.y + (previous.y - corner.y) * fraction)
            let end = CGPoint(x: corner.x + (next.x - corner.x) * fraction, y: corner.y + (next.y - corner.y) * fraction)
            if k == 0 { path.move(to: start) } else { path.addLine(to: start) }
            path.addQuadCurve(to: end, control: corner)
        }
        path.closeSubpath()
        return path
    }
}

extension View {
    /// A two-finger horizontal swipe on the trackpad while the pointer is over this view:
    /// -1 for a swipe toward the previous item, +1 toward the next. Vertical scrolling passes through.
    func onHorizontalSwipe(_ action: @escaping (Int) -> Void) -> some View {
        modifier(HorizontalSwipe(action: action))
    }
}

private struct HorizontalSwipe: ViewModifier {
    let action: (Int) -> Void
    @State private var monitor = SwipeMonitor()

    func body(content: Content) -> some View {
        content
            .onHover { monitor.isHovering = $0 }
            .onAppear { monitor.start(action) }
            .onDisappear { monitor.stop() }
    }
}

/// Watches scroll-wheel events for one horizontal swipe per gesture.
@Observable
private final class SwipeMonitor {
    var isHovering = false
    @ObservationIgnored private var token: Any?
    @ObservationIgnored private var travel: CGFloat = 0
    @ObservationIgnored private var fired = false

    func start(_ action: @escaping (Int) -> Void) {
        guard token == nil else { return }
        token = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event, action) }
            return event
        }
    }

    func stop() {
        if let token { NSEvent.removeMonitor(token) }
        token = nil
    }

    private func handle(_ event: NSEvent, _ action: (Int) -> Void) {
        if event.phase.contains(.began) { travel = 0; fired = false }
        guard isHovering, event.hasPreciseScrollingDeltas, !fired, event.phase.contains(.changed) else { return }
        travel += event.scrollingDeltaX
        guard abs(travel) > Space.section * 1.5, abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else { return }
        fired = true
        // Fingers moving left bring in the next grid, like turning a page.
        let towardLeft = event.isDirectionInvertedFromDevice ? travel < 0 : travel > 0
        action(towardLeft ? 1 : -1)
    }
}
