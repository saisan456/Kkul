import AppKit
import KkulKit
import SwiftUI

/// The popup's window: floats over every app and space without taking focus, so the app you're
/// reading keeps its keyboard. Sits above the word, below it near the top of the screen.
final class LookupPanel: NSPanel {
    private var anchor: CGRect = .zero
    private var hosting: NSView?
    /// True while the popup sits below the word, so its tail points up.
    private(set) var isBelow = false

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Shows the popup over a word (a rectangle in top-left screen coordinates).
    func present(_ content: some View, over word: CGRect, below: Bool) {
        anchor = word
        // The popup's content follows the lookup by itself; a new view only when the tail flips.
        // (A panel always has a content view, so keep track of our own.)
        if hosting == nil || below != isBelow {
            let view = NSHostingView(rootView: AnyView(content))
            view.sizingOptions = [.intrinsicContentSize]
            contentView = view
            hosting = view
        }
        isBelow = below
        contentView?.layoutSubtreeIfNeeded()
        place()
        if !isVisible { orderFrontRegardless() }
    }

    /// Fits the popup to its content again (a new choice, Added).
    func resize() { place() }

    func dismiss() { orderOut(nil) }

    private func place() {
        guard let hosting else { return }
        let size = hosting.fittingSize
        let height = NSScreen.screens.first?.frame.maxY ?? 0
        // The word in Cocoa coordinates (origin bottom left).
        let word = CGRect(x: anchor.minX, y: height - anchor.maxY, width: anchor.width, height: anchor.height)
        let screen = NSScreen.screens.first { $0.frame.intersects(word) }?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        let gap = Space.xs
        var origin = CGPoint(x: word.midX - size.width / 2, y: isBelow ? word.minY - gap - size.height : word.maxY + gap)
        origin.x = min(max(origin.x, screen.minX + Space.sm), screen.maxX - size.width - Space.sm)
        setFrame(CGRect(origin: origin, size: size), display: true)
    }
}

/// A glowing honey line under the word. Clicks pass through it.
final class UnderlinePanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        animationBehavior = .none
        contentView = NSHostingView(rootView: HoneyUnderline())
    }

    override var canBecomeKey: Bool { false }

    func present(under word: CGRect) {
        let height = NSScreen.screens.first?.frame.maxY ?? 0
        let glow = Space.xs + 2
        setFrame(CGRect(x: word.minX - glow, y: height - word.maxY - glow, width: word.width + glow * 2, height: glow * 2 + 3),
                 display: true)
        if !isVisible { orderFrontRegardless() }
    }

    func dismiss() { orderOut(nil) }
}

private struct HoneyUnderline: View {
    var body: some View {
        Capsule()
            .fill(MascotPalette.body)
            .frame(height: 3) // grid: ok the underline's weight
            .shadow(color: MascotPalette.body.opacity(0.7), radius: 3)
            .padding(.horizontal, Space.xs + 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The popup: the honey drop peeking from the corner of a warm bubble, the word's dictionary
/// form, pronunciation, level, meanings and Japanese, its Anki status, and the keys.
struct LookupPopup: View {
    @Environment(AppModel.self) private var model
    let lookup: HoverLookup
    /// Bottom: the popup sits above the word; top: below it.
    var tail: Edge = .bottom

    var body: some View {
        let result = lookup.result
        HStack(alignment: .top, spacing: Space.md) {
            HoneyDrop(mood: mood(result), reaction: .bounce, trigger: result?.cheer ?? 0)
                .frame(width: Layout.lookupDrop, height: Layout.lookupDrop)
            VStack(alignment: .leading, spacing: Space.xs + Space.xs / 2) {
                if let result, let word = result.word {
                    found(word, result)
                } else {
                    Text(result?.chunk ?? "").font(.headline)
                    Text("Not in your dictionaries. It may be slang or a typo.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    keys([("M", "Mine the line")])
                }
            }
            .frame(width: Layout.lookupWidth, alignment: .leading)
        }
        .padding(.leading, Space.md)
        .padding(.trailing, Space.lg)
        .padding(.vertical, Space.md)
        .background(BubbleShape(tail: tail).fill(Surface.card))
        .overlay(BubbleShape(tail: tail).stroke(Surface.hairline, lineWidth: 1))
        .elevation(.floating)
        .padding(Space.lg)
        .fixedSize()
    }

    @ViewBuilder
    private func found(_ word: FoundWord, _ result: LookupResult) -> some View {
        let level = WordLevel(dictionaryLevel: word.dictionaryLevel, frequencyRank: word.frequencyRank)
        HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
            Text(word.korean).font(.title2.weight(.bold))
            if let ipa = word.pronunciation, !ipa.isEmpty {
                Text(ipa).font(.callout.monospaced()).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: Space.sm)
            StatusChip(state: model.words.state(word.korean))
            Text(level.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, Space.sm)
                .padding(.vertical, Space.xs / 2)
                .background(level.color, in: Capsule())
        }
        if result.chunk != word.korean {
            Text("\(result.chunk) → \(word.korean)")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        Text(word.senses.prefix(3).joined(separator: " · "))
            .font(.body)
            .fixedSize(horizontal: false, vertical: true)
        if model.addsJapanese, !word.japanese.isEmpty {
            Text(word.japanese.prefix(2).joined(separator: "、")).font(.callout).foregroundStyle(Palette.accentText)
        }
        if result.choices.count > 1 {
            HStack(spacing: Space.xs) {
                ForEach(Array(result.choices.enumerated()), id: \.offset) { index, choice in
                    Text(choice.korean)
                        .font(.caption.weight(index == result.index ? .semibold : .regular))
                        .foregroundStyle(index == result.index ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(.secondary))
                        .padding(.horizontal, Space.sm)
                        .padding(.vertical, Space.xs / 2)
                        .background(index == result.index ? Palette.accent : Surface.hover, in: Capsule())
                }
                Text("← →").font(.caption).foregroundStyle(.secondary)
            }
        }
        if let problem = result.problem {
            Text(problem).font(.caption).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
        }
        HStack(spacing: Space.sm) {
            if result.isInAnki {
                Label("In Anki", systemImage: "checkmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, Space.sm)
                    .padding(.vertical, Space.xs / 2)
                    .background(Palette.levelBeginner, in: Capsule())
            } else {
                Button(result.isAdding ? "Adding…" : "Add to Anki") { lookup.add() }
                    .buttonStyle(.honeyProminent)
                    .controlSize(.small)
                    .disabled(result.isAdding)
                    .help("Add this word to Anki (A)")
            }
            Button("Hear", systemImage: "speaker.wave.2.fill") { lookup.hear() }
                .controlSize(.small)
                .help("Hear the word (P)")
            Spacer(minLength: 0)
            if result.fromScreen {
                Label("Read from screen", systemImage: "text.viewfinder")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        let mark = model.words.mark(of: word.korean)
        let marks = [("K", mark == .known ? "Unmark" : "Known"), ("I", mark == .ignored ? "Unignore" : "Ignore")]
        // Esc closes too; Settings › Lookup lists it, the popup has no room.
        keys((result.isInAnki ? [] : [("A", "Add")]) + [("P", "Hear"), ("M", "Mine")] + marks)
    }

    private func keys(_ items: [(String, String)]) -> some View {
        HStack(spacing: Space.sm) {
            ForEach(items, id: \.0) { key, name in
                HStack(spacing: Space.xs / 2) {
                    Text(key)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, Space.xs)
                        .background(Surface.hover, in: .rounded(Radius.xs))
                    Text(name).font(.caption2)
                }
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(.secondary)
            }
        }
    }

    private func mood(_ result: LookupResult?) -> HoneyDrop.Mood {
        guard let result else { return .awake }
        if result.word == nil { return .searching }
        if result.isInAnki { return .happy }
        return .awake
    }
}
