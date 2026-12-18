import SwiftUI

/// Fixed widths. Spacing lives in `Space` (Grid.swift).
enum Layout {
    // Columns. The window's smallest width is the sum of the widest page's
    // columns, so no page is ever pushed past the window's edges.
    /// The grammar list column next to the detail.
    static let listColumn = (min: CGFloat(260), ideal: CGFloat(320), max: CGFloat(360))
    /// The grammar course switch and known counter in the corner of the trail's first scene.
    static let trailSwitch: CGFloat = 220
    /// The detail column's smallest width.
    static let detailMin: CGFloat = 340
    /// Mine's details panel (the selected word), its sheet and margins included.
    static let detailsPanel: CGFloat = 280
    /// The Stats page's content width from which the headline cards sit four in a row and
    /// Vocabulary and Grammar side by side. Narrower, they go 2 × 2 and stack.
    static let statsWide: CGFloat = 720
    /// The largest honeycomb cell on the Stats grids (center to corner). On a narrow page the
    /// cells shrink so a whole year fits.
    static let honeycombCell: CGFloat = 9
    /// The welcome tour: the drop beside each step's words, the big drop on the first and
    /// last screens, the width of the drop's speech bubble, and of a step's content.
    static let tourDrop: CGFloat = 64
    static let tourHeroDrop: CGFloat = 150
    static let tourBubble: CGFloat = 440
    static let tourContent: CGFloat = 640
    /// The flash card and the honey jar in the tour's demo.
    static let tourCard = CGSize(width: 192, height: 120)
    static let tourJar = CGSize(width: 64, height: 76)
    /// Hover lookup: the drop in the popup, the width of its text, and the room it needs above
    /// a word before it flips below.
    static let lookupDrop: CGFloat = 44
    static let lookupWidth: CGFloat = 300
    static let lookupRoom: CGFloat = 220
    /// The menu bar drop's panel.
    static let menuBarWidth: CGFloat = 268
    /// A milestone badge on the Stats page.
    static let milestoneBadge: CGFloat = 44
    /// Slack on top of the columns, so the toolbar (Anki status, the tabs,
    /// the grammar filter and search, the clock) still fits in one row.
    static let windowChrome: CGFloat = 80

    /// The main window's smallest size (680 wide). This fits Grammar (list
    /// and detail) and Mine with the details panel open; the *-narrow snapshots
    /// check both.
    static let windowMin = CGSize(width: listColumn.min + detailMin + windowChrome, height: 480)
    /// Reading width for long text, like a grammar entry.
    static let readingWidth: CGFloat = 680
    /// The Settings window.
    static let settingsWidth: CGFloat = 520
    /// The sheet with every past text.
    static let sessionsSheet = CGSize(width: 520, height: 560)
    /// The Dictionaries list in Settings.
    static let dictionariesHeight: CGFloat = 440
    /// A popover with a short message, like the Anki status.
    static let popoverWidth: CGFloat = 320
    /// The grammar name column in Mine's "Grammar in This Text".
    static let grammarNameColumn = (min: CGFloat(120), max: CGFloat(280))
    /// Height of a Kkul button (Components.swift).
    static let buttonHeight: CGFloat = 28
    /// A segment's thumb in `HoneySegmented`: with its 3 pt track, as tall as a button.
    static let segmentHeight: CGFloat = 22
    /// The text column of an empty page (the mascot and its friendly line).
    static let emptyStateWidth: CGFloat = 320
    /// Mine's text column (S-040), and the narrowest the words beside it may get before the
    /// text folds back to the top of the page.
    static let textColumn: CGFloat = 340
    static let wordsColumnMin: CGFloat = 460
    /// The full-text popover on a narrow Mine page.
    static let fullTextPopover = CGSize(width: 520, height: 360)
    /// Status dot, like Anki connected.
    static let dot: CGFloat = 8
}
