import SwiftUI

/// Corner radii. Kkul is soft and friendly: rounded, never sharp, never pill-shaped
/// for blocks. Inner corners are concentric: inner = outer - inset.
enum Radius {
    /// Chips, key caps, small thumbnails.
    static let xs: CGFloat = 6
    /// Controls and images inside a row.
    static let sm: CGFloat = 8
    /// Row hover and selection fills.
    static let row: CGFloat = 10
    /// Cards and grouped blocks.
    static let md: CGFloat = 12
    /// Large hero cards and the Settings preview.
    static let lg: CGFloat = 18
    /// Floating glass panels.
    static let xl: CGFloat = 26
}

extension Shape where Self == RoundedRectangle {
    /// A continuous rounded rectangle from the radius scale: `.rounded(Radius.md)`.
    static func rounded(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }
}
