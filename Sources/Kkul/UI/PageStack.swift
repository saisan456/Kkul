import KkulKit
import SwiftData
import SwiftUI

/// The window's pages. A page is built the first time it shows (or soon after launch, see
/// `AppModel.prepareOtherPages`) and then stays built, hidden, so switching tabs only shows it:
/// rebuilding Grammar's list or Mine's words took 0.5 to 1 s on every switch.
/// Hidden pages can't be clicked, focused or read by VoiceOver.
struct PageStack: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            ForEach(Page.allCases.filter { model.builtPages.contains($0) || $0 == model.page }) { page in
                let active = page == model.page
                PageView(page: page)
                    // A page wider than the window (Stats at the narrowest size) must not widen
                    // the stack, or every other page shifts off the pixel grid.
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    .opacity(active ? 1 : 0)
                    .allowsHitTesting(active)
                    .accessibilityHidden(!active)
                    // Not .disabled: that restyles every control on both pages (slow). Each page
                    // takes the keyboard focus when it shows instead (onPageShown), so keys
                    // never reach a hidden page.
                    .environment(\.isActivePage, active)
            }
            // Grammar's search field: on a tiny view of its own, so it leaves the toolbar with
            // Grammar while the (hidden) Grammar page stays built.
            if let source = model.page.grammarSource {
                GrammarSearchField(source: source)
            }
        }
    }
}

/// One page. Only `page` goes in, so switching tabs never rebuilds it.
private struct PageView: View {
    let page: Page

    var body: some View {
        switch page {
        case .mine: MinePage()
        #if PRIVATE_COURSE
        case .grammar: GrammarPage(source: .course)
        #endif
        case .grammarOfficial: GrammarPage(source: .nikl)
        case .review: ReviewPage()
        case .stats: StatsPage()
        }
    }
}

/// A toolbar slot that shows the current page's button: on Mine Recent Texts and Show Details,
/// on Grammar Show Current Checkpoint, on Review and Stats nothing.
struct PageToolbarButton: View {
    enum Slot { case first, second }
    @Environment(AppModel.self) private var model
    let slot: Slot

    var body: some View {
        switch (slot, model.page) {
        case (.first, .mine):
            // Recent texts belong to mining, so the clock lives on Mine only.
            RecentSessionsButton()
        case (.second, .mine):
            Button("Show Details", systemImage: "sidebar.trailing") { model.showsInspector.toggle() }
                .buttonStyle(.automatic)
                .help("Show the selected word's details (⌥⌘I)")
        case (.first, _) where model.page.grammarSource != nil:
            Button("Show Current Checkpoint", systemImage: "location") { model.showCurrentCheckpoint() }
                .buttonStyle(.automatic)
                .help("Scroll to where Kkul stands on the trail (⇧⌘J)")
        default:
            Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
        }
    }
}

private struct GrammarSearchField: View {
    @Environment(AppModel.self) private var model
    let source: GrammarSource

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .searchable(text: Binding(get: { model.grammarSearches[source] ?? "" }, set: { model.grammarSearches[source] = $0 }),
                        placement: .toolbar, prompt: "Search Grammar")
    }
}

extension View {
    /// Runs `action` when this view's page comes back to the front. A modifier of its own, so
    /// the page's big lists don't recompute when a tab changes.
    func onPageShown(_ action: @escaping () -> Void) -> some View {
        modifier(PageShown(action: action))
    }

    /// Calls `saved` with whether this view's page is showing, on every database save.
    func onSave(_ saved: @escaping (_ isShowing: Bool) -> Void) -> some View {
        modifier(SaveWatcher(saved: saved))
    }
}

private struct PageShown: ViewModifier {
    @Environment(\.isActivePage) private var isActive
    let action: () -> Void

    func body(content: Content) -> some View {
        content.onChange(of: isActive) { _, active in if active { action() } }
    }
}

private struct SaveWatcher: ViewModifier {
    @Environment(\.isActivePage) private var isActive
    let saved: (Bool) -> Void

    func body(content: Content) -> some View {
        content.onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in saved(isActive) }
    }
}

extension EnvironmentValues {
    /// False on a page that's built but hidden behind another tab.
    @Entry var isActivePage = true
}

extension AppModel {
    /// Builds the other tabs' pages in the background a moment after launch, one at a time,
    /// so even the first switch to them is instant.
    func prepareOtherPages() async {
        guard !Snapshot.isRunning, !SelfTest.requested else { return }
        try? await Task.sleep(for: .seconds(1.5))
        for page in [Page.mine, lastGrammarPage, .stats] where !builtPages.contains(page) && page != self.page {
            builtPages.insert(page)
            try? await Task.sleep(for: .seconds(0.4))
        }
    }
}
