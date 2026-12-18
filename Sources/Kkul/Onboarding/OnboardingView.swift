import KkulKit
import SwiftUI

/// The welcome tour (S-034), filling the main window on one cream sheet (owner's pick
/// "A · Guide in the corner", 2026-11-22): a honey progress bar across the top, the drop
/// talking from a bubble at the top left, the step in the middle, and pressable Back and
/// Continue buttons along the bottom. The first and last screens put the drop large in the middle.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool

    private var tour: Tour { model.tour }
    private var step: TourStep { tour.step }

    var body: some View {
        VStack(spacing: 0) {
            if !step.isHero {
                header
            }
            ZStack {
                page
                    .id(step)
                    .transition(slide)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .clipped()
            Rectangle().fill(Surface.hairline).frame(height: 1)
            footer
        }
        .overlay {
            if step == .done { HoneyConfetti() }
        }
        .overlay(alignment: .topTrailing) {
            if step == .welcome {
                Button("Skip tour") { model.skipTour() }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .padding(Space.lg)
                    .help("Go to the end of the tour")
            }
        }
        .pageSheet()
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(.return) {
            if tour.isTyping { tour.finishTyping += 1 } else { model.tourNext() }
            return .handled
        }
        .onKeyPress(.escape) {
            model.tourBack()
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Welcome tour, step \(step.rawValue + 1) of \(TourStep.allCases.count)")
    }

    private var header: some View {
        HStack(spacing: Space.md) {
            Button {
                model.tourBack()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .frame(width: Layout.buttonHeight, height: Layout.buttonHeight)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Back (Esc)")
            .accessibilityLabel("Back")
            HoneyProgress(fraction: Double(step.rawValue) / Double(TourStep.allCases.count - 1))
            Button("Skip tour") { model.skipTour() }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Go to the end of the tour")
        }
        .padding(.horizontal, Space.xxl)
        .padding(.top, Space.xl)
        .padding(.bottom, Space.sm)
    }

    @ViewBuilder
    private var page: some View {
        if step.isHero {
            VStack(spacing: Space.lg) {
                SpeechBubble(text: line, tail: .bottom)
                LivelyDrop(mood: mood, entrance: step == .welcome)
                    .frame(width: Layout.tourHeroDrop, height: Layout.tourHeroDrop)
                if step == .done { DoneTips() }
            }
            .padding(Space.xxl)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.lg) {
                    HStack(alignment: .top, spacing: Space.md) {
                        LivelyDrop(mood: mood, entrance: false)
                            .frame(width: Layout.tourDrop, height: Layout.tourDrop)
                        SpeechBubble(text: line, tail: .leading)
                            .padding(.leading, Space.xs)
                    }
                    TourStepContent(step: step)
                }
                .frame(maxWidth: Layout.tourContent, alignment: .leading)
                .padding(.horizontal, Space.xxl)
                .padding(.vertical, Space.md)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private var footer: some View {
        HStack(spacing: Space.md) {
            switch step {
            case .welcome:
                Button("I've used Kkul before") { model.tourSecondary() }
                    .buttonStyle(.pressableQuiet)
                    .help("Skip the tour of Kkul's places and go to setup")
            case .done:
                Button("Try a sample text") { model.tourSecondary() }
                    .buttonStyle(.pressableQuiet)
                    .help("Open the Mine page with a short Korean text to try")
            default:
                Button("Back") { model.tourBack() }
                    .buttonStyle(.pressableQuiet)
                    .help("Back (Esc)")
            }
            Spacer(minLength: Space.md)
            if step.isOptional || step.canWait {
                Button(step.isOptional ? "Skip" : "Later") { model.tourSecondary() }
                    .buttonStyle(.pressableQuiet)
                    .help(step.isOptional ? "Keep the usual settings" : "Set this up later in Settings")
            }
            Button(primaryTitle) { model.tourNext() }
                .buttonStyle(.pressable)
                .help("\(primaryTitle) (Return)")
        }
        .padding(.horizontal, Space.xxl)
        .padding(.top, Space.md)
        .padding(.bottom, Space.lg)
    }

    private var primaryTitle: String {
        switch step {
        case .welcome: "Let's get started"
        case .done: "Mine your first text"
        default: "Continue"
        }
    }

    private var slide: AnyTransition {
        guard !Motion.reduceMotion else { return .opacity }
        return .asymmetric(insertion: .move(edge: tour.direction > 0 ? .trailing : .leading).combined(with: .opacity),
                           removal: .opacity)
    }

    // MARK: The drop

    private var mood: HoneyDrop.Mood {
        switch step {
        case .welcome, .japanese, .decks: .awake
        case .demo: .searching
        case .places, .media: .happy
        case .dictionaries:
            if !model.library.jobs.isEmpty || model.library.hasTranslations { .happy }
            else if (tour.found ?? []).isEmpty { .searching } else { .happy }
        case .reader: model.reader.usesKiwi ? .happy : .awake
        case .lookup: model.lookup.isEnabled && model.lookup.hasAccessibility ? .happy : .awake
        #if PRIVATE_COURSE
        case .grammar: tour.isNudging ? .worried : .awake
        #endif
        case .anki:
            switch model.anki.state {
            case .connected: .happy
            case .ankiNotOpen: .worried
            default: .awake
            }
        case .done: .proud
        }
    }

    private var line: String {
        switch step {
        case .welcome:
            return "안녕! I'm **Kkul**. I make learning Korean fun by turning the videos and songs you love into Korean lessons."
        case .demo: return "Watch this! I find every word you don't know yet and turn it into a card."
        case .places: return "Kkul has three places. Here's the quick tour."
        case .japanese: return "Do you read Japanese? I can add the Japanese meaning to your cards."
        case .dictionaries:
            if !model.library.jobs.isEmpty { return "Importing in the background. You can keep going!" }
            if tour.isChoosing { return "Tick the ones you want. You can change this later in Settings." }
            if !(tour.found ?? []).isEmpty { return "I found your Yomichan dictionaries! Import them all, or pick the ones you want." }
            if model.library.hasTranslations { return "Your dictionaries are ready. I know lots of words now!" }
            return "I learn words from your dictionaries. Add at least one Korean–English dictionary."
        case .reader:
            if model.reader.usesKiwi {
                return model.reader.state == .ready ? "Kiwi is ready. I'll read with it from now on!" : "Great pick! Kiwi is downloading, so let's keep going."
            }
            return "I can read words two ways. Want me to use Kiwi, a smarter reader?"
        case .lookup:
            if model.lookup.isEnabled && model.lookup.hasAccessibility { return "Now Shift works everywhere! Want me to stay close by?" }
            return "I can help outside Kkul too. Want to look up words anywhere?"
        #if PRIVATE_COURSE
        case .grammar: return tour.isNudging ? "Pick one first!" : "I teach grammar too! Which courses would you like?"
        #endif
        case .media: return "Cards are sweeter with a picture and a voice."
        case .anki:
            return model.anki.state.isConnected ? "We're connected! Your cards have a home." : "Let's connect Anki, where your cards will live."
        case .decks: return "Where should I put your new cards?"
        case .done: return "You're all set! Let's mine your first text."
        }
    }
}

/// The honey drop, livelier for the tour: it breathes, hops now and then, bounces when its
/// mood changes or the tour cheers, and drops in on the welcome screen.
struct LivelyDrop: View {
    @Environment(AppModel.self) private var model
    let mood: HoneyDrop.Mood
    let entrance: Bool
    @State private var hops = 0
    @State private var landed = false

    var body: some View {
        HoneyDrop(mood: mood, reaction: .bounce, trigger: hops + model.tour.cheer, breathes: true)
            .offset(y: entrance && !landed ? -Layout.tourHeroDrop * 2 : 0) // grid: ok the drop falling in
            .opacity(entrance && !landed ? 0 : 1)
            .onChange(of: mood) { hops += 1 }
            .task {
                guard !Motion.reduceMotion, !Snapshot.isRunning else { landed = true; return }
                if entrance {
                    withAnimation(Motion.land) { landed = true }
                    try? await Task.sleep(for: .seconds(0.45))
                    hops += 1
                }
                // A little hop every few seconds, so the drop feels alive.
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(entrance ? 3.2 : 5))
                    if Task.isCancelled { return }
                    hops += 1
                }
            }
    }
}
