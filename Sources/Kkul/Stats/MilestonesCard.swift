import KkulKit
import SwiftUI

/// Badges for word counts, streaks and finished official levels (S-032), as soft honeycomb
/// cells: earned ones in the mascot's honey (the same in both modes, like the brand), the
/// rest muted with a lock.
struct MilestonesCard: View {
    let milestones: [Milestone]
    let nextWords: Int?
    let wordsAdded: Int

    var body: some View {
        StatsCard(title: "Milestones") {
            if let nextWords {
                Text("Next: \(nextWords.formatted()) words · \((nextWords - wordsAdded).formatted()) to go")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        } content: {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: Layout.milestoneBadge * 1.75), spacing: Space.md, alignment: .top)],
                      alignment: .leading, spacing: Space.md) {
                ForEach(milestones) { MilestoneBadge(milestone: $0) }
            }
        }
    }
}

private struct MilestoneBadge: View {
    let milestone: Milestone
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(spacing: Space.xs) {
            ZStack {
                // A deeper rim peeking out below, the cell, a lighter face, and a little shine.
                Hexagon(cornerRadius: size * 0.16)
                    .fill(milestone.isEarned ? MascotPalette.shade : Surface.hairline)
                    .offset(y: Space.xs / 2) // grid: ok badge depth, not layout
                Hexagon(cornerRadius: size * 0.16)
                    .fill(milestone.isEarned ? MascotPalette.body : Surface.heatEmpty)
                Hexagon(cornerRadius: size * 0.12)
                    .fill(milestone.isEarned ? MascotPalette.shine : Surface.card)
                    .frame(width: size * 0.74, height: size * 0.74)
                    .offset(y: -1) // grid: ok badge face, not layout
                // Shine on honey only: a white film over brown turns it olive.
                if milestone.isEarned {
                    Ellipse()
                        .fill(.white.opacity(0.5))
                        .frame(width: size * 0.22, height: size * 0.11)
                        .rotationEffect(.degrees(-20))
                        .offset(x: -size * 0.16, y: -size * 0.2) // grid: ok shine, not layout
                }
                Image(systemName: milestone.isEarned ? "checkmark" : "lock.fill")
                    .font(.system(size: size * (milestone.isEarned ? 0.3 : 0.24), weight: .bold, design: .rounded))
                    .foregroundStyle(milestone.isEarned ? AnyShapeStyle(Palette.ink) : AnyShapeStyle(.secondary))
                if contrast == .increased {
                    Hexagon(cornerRadius: size * 0.16).stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                }
            }
            .frame(width: size, height: size * 0.9)
            Text(milestone.title)
                .font(.caption)
                .foregroundStyle(milestone.isEarned ? .primary : .secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(milestone.title)
        .accessibilityValue(milestone.isEarned ? "Earned" : "Not yet")
        .help(milestone.isEarned ? "Earned: \(milestone.title)" : "Not yet: \(milestone.title)")
    }

    private var size: CGFloat { Layout.milestoneBadge }
}
