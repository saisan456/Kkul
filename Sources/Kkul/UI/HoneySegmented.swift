import SwiftUI

/// Kkul's segmented control: the page tabs' honey pill on a tan track, springing to the
/// new choice. Use it in place of `.pickerStyle(.segmented)`, whose gray thumb reads as
/// disabled on cream.
///   HoneySegmented("Status", selection: $status, options: GrammarStatus.allCases.map { .init($0, $0.title) })
struct HoneySegmented<Value: Hashable>: View {
    struct Option {
        let value: Value
        let title: String
        var symbol: String?

        init(_ value: Value, _ title: String, symbol: String? = nil) {
            self.value = value
            self.title = title
            self.symbol = symbol
        }
    }

    let title: String
    @Binding var selection: Value
    let options: [Option]
    @Namespace private var thumb

    init(_ title: String, selection: Binding<Value>, options: [Option]) {
        self.title = title
        self._selection = selection
        self.options = options
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { option in
                Segment(option: option, isSelected: option.value == selection, thumb: thumb) {
                    selection = option.value
                }
            }
        }
        .padding(Self.inset)
        .background(Surface.hover, in: Capsule())
        .animation(Motion.stretch, value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    /// The track around the thumb.
    private static var inset: CGFloat { Space.xs - 1 } // grid: ok the thumb sits 3 pt in, like the page tabs' track
}

private struct Segment<Value: Hashable>: View {
    let option: HoneySegmented<Value>.Option
    let isSelected: Bool
    let thumb: Namespace.ID
    let pick: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: pick) {
            Group {
                if let symbol = option.symbol {
                    Label(option.title, systemImage: symbol).labelStyle(.titleAndIcon)
                } else {
                    Text(option.title)
                }
            }
            .font(.callout.weight(isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? AnyShapeStyle(Palette.onAccent) : hovering ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            .padding(.horizontal, Space.md)
            .frame(minHeight: Layout.segmentHeight)
            .background {
                if isSelected {
                    Capsule()
                        .fill(Palette.accent)
                        .shadow(color: Palette.accent.opacity(0.35), radius: 3, y: 1)
                        .matchedGeometryEffect(id: "thumb", in: thumb)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.hover, value: hovering)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
