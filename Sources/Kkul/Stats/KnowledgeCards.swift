import KkulKit
import SwiftUI

/// How much of everyday Korean you've mined (S-030): coverage of the most common words,
/// words by level, and the word you met most this month. Counts words added through Kkul.
struct VocabularyCard: View {
    let stats: StudyStats
    let topWord: (korean: String, count: Int)?

    var body: some View {
        StatsCard(title: "Vocabulary") {
            VStack(alignment: .leading, spacing: Space.sm) {
                Text("How much of everyday Korean you've added")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ForEach(StudyStats.coverageBands, id: \.self) { band in
                    let share = stats.coverage(top: band)
                    StatsBarRow(label: "Top \(band.formatted()) words",
                                value: share.formatted(.percent.precision(.fractionLength(0))),
                                segments: [(share, Surface.heat(3))])
                }
            }
            levels
            if let topWord {
                HStack(spacing: Space.xs) {
                    Text("Met most this month:")
                        .foregroundStyle(.secondary)
                    Text(topWord.korean).fontWeight(.semibold)
                    Text(topWord.count == 1 ? "· once" : "· \(topWord.count) times")
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
                .padding(.horizontal, Space.md)
                .padding(.vertical, Space.sm)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Surface.hover, in: .rounded(Radius.sm))
            }
        }
    }

    private var levels: some View {
        let total = max(stats.wordsAdded, 1)
        let counts = WordLevel.allCases.map { ($0, stats.wordsByLevel[$0] ?? 0) }
        return VStack(alignment: .leading, spacing: Space.sm) {
            StatsBarRow(label: "By level", value: "\(stats.wordsAdded.formatted()) words",
                        segments: counts.map { (Double($0.1) / Double(total), $0.0.color) })
            HStack(spacing: Space.md) {
                ForEach(counts, id: \.0) { level, count in
                    LegendDot(color: level.color, text: "\(level.title) \(count.formatted())")
                }
            }
        }
    }
}

/// Known and Learning for each level of NIKL's official list (S-031), and the next point to study.
struct GrammarProgressCard: View {
    let levels: [GrammarLevelProgress]
    let next: GrammarPoint?
    let open: (GrammarPoint) -> Void

    var body: some View {
        StatsCard(title: "Grammar") {
            Text("Official list · 336 points")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        } content: {
            VStack(alignment: .leading, spacing: Space.sm) {
                ForEach(levels) { level in
                    StatsBarRow(label: level.name, value: "\(level.known) / \(level.total)",
                                segments: [(Double(level.known) / Double(max(level.total, 1)), Surface.heat(4)),
                                           (Double(level.learning) / Double(max(level.total, 1)), Surface.heat(2))])
                }
            }
            HStack(spacing: Space.md) {
                LegendDot(color: Surface.heat(4), text: "Known")
                LegendDot(color: Surface.heat(2), text: "Learning")
            }
            if let next {
                HStack(spacing: Space.sm) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Up next").font(.caption).foregroundStyle(.secondary)
                        HStack(spacing: Space.xs) {
                            Text(next.official?.form ?? next.title).fontWeight(.semibold)
                            if let official = next.official {
                                Text("· \(OfficialGrammar.levelName(official.level))").foregroundStyle(.secondary)
                            }
                        }
                    }
                    .font(.subheadline)
                    Spacer(minLength: Space.sm)
                    Button("Open") { open(next) }
                        .help("Show this grammar point on the Grammar page")
                }
                .padding(.horizontal, Space.md)
                .padding(.vertical, Space.sm)
                .background(Surface.hover, in: .rounded(Radius.sm))
            }
        }
    }
}

/// A label, its value on the right, and a bar under them.
struct StatsBarRow: View {
    let label: String
    let value: String
    /// Shares of the whole (0…1) and their colors, left to right.
    let segments: [(Double, Color)]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack {
                Text(label).foregroundStyle(.secondary)
                Spacer(minLength: Space.sm)
                Text(value).monospacedDigit()
            }
            .font(.subheadline)
            StatsBar(segments: segments)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }
}

/// A rounded bar filled from the left by each segment.
struct StatsBar: View {
    let segments: [(Double, Color)]

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    Rectangle()
                        .fill(segment.1)
                        .frame(width: proxy.size.width * min(max(segment.0, 0), 1))
                }
                Spacer(minLength: 0)
            }
        }
        .frame(height: Layout.dot)
        .background(Surface.heatEmpty)
        .clipShape(Capsule())
    }
}

/// A colored dot and its name, for a chart's key.
struct LegendDot: View {
    let color: Color
    let text: String

    var body: some View {
        HStack(spacing: Space.xs) {
            Circle().fill(color).frame(width: Layout.dot, height: Layout.dot)
            Text(text)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

extension WordLevel {
    /// The level badge's color.
    var color: Color {
        switch self {
        case .beginner: Palette.levelBeginner
        case .intermediate: Palette.levelIntermediate
        case .advanced: Palette.levelAdvanced
        }
    }
}
