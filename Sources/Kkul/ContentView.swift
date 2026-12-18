import AppKit
import SwiftData
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    /// The window's real scheme: inside the toolbar, glass over the espresso frame reports dark.
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        @Bindable var model = model
        Group {
            if model.showsTour {
                OnboardingView()
            } else {
                PageStack()
            }
        }
        // Pages swap at once, whatever animation the change came in: animating a
        // whole page (and the inspector column with it) is what stuttered.
        .transaction(value: model.page) { $0.animation = nil }
        .buttonStyle(.honey)
        .navigationTitle(model.page.title)
        .espressoFrame()
        // The tabs say where you are, so the window shows no title.
        .toolbar(removing: .title)
        .toolbar {
            // The tour fills the window on its own; the tabs come back when it ends.
            if !model.showsTour {
                ToolbarItem(placement: .navigation) {
                    AnkiStatusButton(windowScheme: colorScheme).buttonStyle(.automatic)
                }
                // Leading, after the Anki status, not centered: the centered spot moves
                // between pages (Mine's details panel narrows the page), so the tabs jumped.
                ToolbarItem(placement: .navigation) {
                    PageTabs(selection: $model.tab)
                }
                .sharedBackgroundVisibility(.hidden)
                // Each page's own buttons, pushed trailing. The same two slots on every page,
                // only their contents change: adding and removing toolbar items made macOS
                // rebuild the toolbar on every tab switch (about 0.1 s).
                ToolbarSpacer(.flexible)
                ToolbarItem { PageToolbarButton(slot: .first) }
                    .sharedBackgroundVisibility(model.page == .stats || model.page == .review ? .hidden : .automatic)
                ToolbarItem { PageToolbarButton(slot: .second) }
                    .sharedBackgroundVisibility(model.page == .mine ? .automatic : .hidden)
            }
        }
        .sheet(isPresented: $model.showsAllSessions) {
            AllSessionsSheet()
        }
        // The window closing or coming back (S-038): the Dock icon follows it while Kkul can stay in the menu bar.
        .onAppear {
            model.isMainWindowOpen = true
            NSApp.setActivationPolicy(.regular)
        }
        .onDisappear { Background.mainWindowClosed(model) }
        .sheet(isPresented: $model.showsWhatsNew) {
            WhatsNewSheet()
        }
        .sheet(isPresented: $model.showsDownloads) {
            DownloadDictionariesSheet()
        }
        .overlay {
            if model.previewsLookup { LookupPopup(lookup: model.lookup) }
            if model.previewsMenuBar {
                MenuBarPanel()
                    .background(.regularMaterial, in: .rounded(Radius.md))
                    .elevation(.floating)
            }
        }

        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task {
                // Coming back from Anki: check again, and finish a check that couldn't run.
                if await model.anki.check().isConnected,
                   model.currentSession?.words.contains(where: { $0.wordStatus == .notChecked }) == true {
                    await model.checkAnki()
                }
            }
        }
        .task {
            ServiceProvider.shared.model = model
            Task {
                if await model.anki.openAtLaunchIfWanted() { await model.review.refresh() } else { await model.anki.check() }
            }
            SeedData.insertIfRequested(into: model)
            Task { await model.prepareOtherPages() }
            model.backfillStudyLogIfNeeded()
            model.backfillWordMarksIfNeeded()
            if model.shouldStartTour { model.startTour() } else { model.showWhatsNewIfNeeded() }
            MenuState.shared.lookupEnabled = model.lookup.isEnabled
            model.lookup.start()
            SelfTest.runIfRequested(model: model)
            Snapshot.runIfRequested(model: model, openSettings: openSettings)
        }
    }
}
