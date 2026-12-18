import Charts
import KkulKit
import SwiftUI

/// The four headline numbers at the top of Stats, each with a 12-week trend line
/// (S-028). Four in a row on a wide page; 2 × 2 and a size bigger on a narrow one.
struct StatTiles: View {
    let stats: StudyStats
    let grammarKnown: Int
    let columns: Int

    var body: some View {
        let (current, best) = stats.streak(.activity)
        let thisWeek = stats.thisWeek(.added)
        Grid(horizontalSpacing: Space.md, verticalSpacing: Space.md) {
            ForEach(Array(tiles(current: current, best: best, thisWeek: thisWeek).chunked(columns).enumerated()), id: \.offset) { r, row in
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.element.id) { c, tile in
                        StatTile(tile: tile, isLarge: columns < 4)
                            .reveal(index: r * columns + c, key: "stats", onShow: true)
                    }
                }
            }
        }
    }

    private func tiles(current: Int, best: Int, thisWeek: Int) -> [Tile] {
        [
            Tile(id: "words", label: "Words in Anki", value: stats.wordsAdded.formatted(),
                 detail: thisWeek == 0 ? "None this week yet" : "+\(thisWeek) this week", trend: stats.weekly(.added)),
            Tile(id: "streak", label: "Activity streak", value: current == 1 ? "1 day" : "\(current) days",
                 detail: "Best \(best)", trend: stats.weekly(.activity)),
            Tile(id: "grammar", label: "Grammar known", value: grammarKnown.formatted(),
                 detail: "of 336 official points", trend: stats.weekly(.grammar)),
            Tile(id: "texts", label: "Texts mined", value: stats.textsMined.formatted(),
                 detail: "\(stats.charactersMined.formatted()) characters", trend: stats.weekly(.mined)),
        ]
    }

    struct Tile: Identifiable {
        let id: String
        let label: String
        let value: String
        let detail: String
        let trend: [Int]
    }
}

private struct StatTile: View {
    let tile: StatTiles.Tile
    let isLarge: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(tile.label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(tile.value)
                .font(.system(isLarge ? .largeTitle : .title, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(tile.detail)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Sparkline(values: tile.trend)
                .frame(height: Space.xxl)
                .padding(.top, Space.xs)
        }
        .padding(isLarge ? Space.lg : Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tile.label)
        .accessibilityValue("\(tile.value), \(tile.detail)")
        .animation(Motion.numberRoll, value: tile.value)
    }
}

/// Twelve weeks as a soft honey line, the latest week marked.
private struct Sparkline: View {
    let values: [Int]

    var body: some View {
        Chart {
            ForEach(Array(values.enumerated()), id: \.offset) { week, value in
                AreaMark(x: .value("Week", week), y: .value("Count", value))
                    .foregroundStyle(Surface.heat(1).opacity(0.7))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Week", week), y: .value("Count", value))
                    .foregroundStyle(Surface.heat(3))
                    .lineStyle(StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)) // grid: ok stroke weight, not layout
                    .interpolationMethod(.monotone)
            }
            if let last = values.last {
                PointMark(x: .value("Week", values.count - 1), y: .value("Count", last))
                    .foregroundStyle(Surface.heat(4))
                    .symbolSize(24)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: 0...Swift.max(values.max() ?? 0, 1))
        .chartLegend(.hidden)
        .accessibilityHidden(true)
    }
}

extension Array {
    /// The array in rows of `size`.
    func chunked(_ size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: Swift.max(size, 1)).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}
