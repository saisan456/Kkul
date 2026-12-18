import AppKit
import KkulKit
import SwiftUI

/// The middle of each tour step, under the drop and its bubble.
struct TourStepContent: View {
    let step: TourStep

    var body: some View {
        switch step {
        case .demo: TourDemo()
        case .places: TourPlaces()
        case .japanese: TourJapanese()
        case .dictionaries: TourDictionaries()
        case .reader: TourReader()
        case .lookup: TourLookup()
        #if PRIVATE_COURSE
        case .grammar: TourGrammar()
        #endif
        case .media: TourMedia()
        case .anki: TourAnki()
        case .decks: TourDecks()
        case .welcome, .done: EmptyView()
        }
    }
}

/// A step's heading and the line under it.
private struct StepTitle: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(title).font(.title2.weight(.bold))
            Text(detail).foregroundStyle(.secondary)
        }
    }
}

// MARK: - Watch this

/// Kkul's core loop on one sentence: the honey sweep, new words marked, a card flipping
/// over, and honey drops falling into the jar.
private struct TourDemo: View {
    @State private var run = 0
    @State private var sweep: CGFloat = -0.4
    @State private var marked = 0
    @State private var flipped = false
    @State private var landed = 0
    @State private var dropping = 0
    @State private var badge = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.lg) {
            StepTitle(title: "Paste anything Korean", detail: "Subtitles, lyrics, a screenshot. Kkul finds the words you don't have yet.")
            sentence
            HStack(spacing: Space.xxl) {
                DemoFlipCard(angle: flipped ? 180 : 0)
                    .animation(Motion.flip, value: flipped)
                Image(systemName: "arrow.right")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.secondary)
                DemoJar(landed: landed, dropping: dropping, badge: badge)
                    .padding(.trailing, Space.section * 2)
                Button("Replay", systemImage: "arrow.counterclockwise") { run += 1 }
                    .help("Play the demo again")
            }
            .frame(maxWidth: .infinity)
        }
        .task(id: run) { await play() }
    }

    private var sentence: some View {
        HStack(spacing: 0) {
            Text("오늘은 ")
            word("날씨", 0)
            Text("가 너무 좋아서 ")
            word("친구", 1)
            Text("랑 ")
            word("한강", 2)
            Text("에 갔어요.")
        }
        .font(.title3)
        .foregroundStyle(.primary)
        .padding(.horizontal, Space.lg)
        .padding(.vertical, Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Surface.card)
        .overlay {
            GeometryReader { proxy in
                LinearGradient(colors: [.clear, Surface.heat(2).opacity(0.6), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: proxy.size.width * 0.3)
                    .offset(x: proxy.size.width * sweep) // grid: ok the sweep moving across
            }
            .allowsHitTesting(false)
        }
        .clipShape(.rounded(Radius.md))
        .accessibilityElement()
        .accessibilityLabel("오늘은 날씨가 너무 좋아서 친구랑 한강에 갔어요. New words: 날씨, 친구, 한강.")
    }

    /// A new word, marked with honey once the sweep has passed. Ink on honey in light mode,
    /// light text on deep honey in dark mode, so it always reads.
    private func word(_ text: String, _ index: Int) -> some View {
        Text(text)
            .fontWeight(marked > index ? .semibold : .regular)
            .padding(.horizontal, Space.xs / 2)
            .background(Surface.mark.opacity(marked > index ? 1 : 0), in: .rounded(Radius.xs))
            .scaleEffect(marked > index ? 1 : 0.92)
            .animation(Motion.celebrate, value: marked)
    }

    private func play() async {
        sweep = -0.4
        marked = 0
        flipped = false
        landed = 0
        dropping = 0
        badge = false
        guard !Snapshot.isRunning, !Motion.reduceMotion else {
            marked = 3
            flipped = true
            landed = 3
            badge = true
            return
        }
        try? await Task.sleep(for: .seconds(0.4))
        withAnimation(Motion.tourSweep) { sweep = 1.1 }
        for index in 1...3 {
            try? await Task.sleep(for: .seconds(0.22))
            marked = index
        }
        try? await Task.sleep(for: .seconds(0.4))
        flipped = true
        try? await Task.sleep(for: .seconds(0.8))
        for index in 1...3 {
            dropping = index
            try? await Task.sleep(for: .seconds(Motion.Beat.drip))
            landed = index
            try? await Task.sleep(for: .seconds(Motion.Beat.stagger * 2))
        }
        badge = true
    }
}

/// A card that flips over without shrinking: the front shows until it's edge-on, then the back.
private struct DemoFlipCard: View, Animatable {
    var angle: Double
    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        let showsBack = angle > 90
        ZStack {
            if showsBack {
                VStack(spacing: Space.xs) {
                    Image(systemName: "sun.max.fill")
                        .font(.title2)
                        .foregroundStyle(Palette.accent)
                        .frame(width: Space.section * 1.5, height: Space.section)
                        .background(Surface.hero, in: .rounded(Radius.sm))
                    Text("weather").font(.headline)
                    Label("てんき【天気】", systemImage: "speaker.wave.2.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .scaleEffect(x: -1)
            } else {
                VStack(spacing: Space.xs) {
                    Text("날씨").font(.largeTitle.weight(.bold))
                    Text("Front of the card").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: Layout.tourCard.width, height: Layout.tourCard.height)
        .card()
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
        .accessibilityElement()
        .accessibilityLabel(showsBack ? "Card back: weather" : "Card front: 날씨")
    }
}

/// The honey jar the cards fall into: each drop lands with a squash, the honey rises,
/// and "+3 cards" pops out with a sparkle.
private struct DemoJar: View {
    let landed: Int
    let dropping: Int
    let badge: Bool

    var body: some View {
        let size = Layout.tourJar
        ZStack(alignment: .bottom) {
            ForEach(1...3, id: \.self) { index in
                DropletShape()
                    .fill(Palette.accent)
                    .frame(width: Space.md, height: Space.md + Space.xs)
                    .offset(x: CGFloat(index - 2) * Space.sm, // grid: ok a drop falling
                            y: dropping >= index ? -size.height * 0.35 : -size.height * 1.6) // grid: ok a drop falling
                    .opacity(dropping >= index && landed < index ? 1 : 0)
                    .animation(Motion.drip, value: dropping)
            }
            jar
                .frame(width: size.width, height: size.height)
                .keyframeAnimator(initialValue: CGSize(width: 1, height: 1), trigger: landed) { content, scale in
                    content.scaleEffect(x: scale.width, y: scale.height, anchor: .bottom)
                } keyframes: { _ in
                    KeyframeTrack {
                        CubicKeyframe(CGSize(width: 1.14, height: 0.86), duration: Motion.Beat.pop * 0.3) // grid: ok squash scale
                        SpringKeyframe(CGSize(width: 0.96, height: 1.06), duration: Motion.Beat.pop * 0.4) // grid: ok squash scale
                        CubicKeyframe(CGSize(width: 1, height: 1), duration: Motion.Beat.pop * 0.3)
                    }
                }
        }
        .overlay(alignment: .topTrailing) {
            HStack(spacing: Space.xs / 2) {
                Image(systemName: "sparkles")
                Text("+3 cards")
            }
            .fixedSize()
            .font(.callout.weight(.bold))
            .foregroundStyle(Palette.onAccent)
            .padding(.horizontal, Space.sm)
            .padding(.vertical, Space.xs / 2)
            .background(Palette.accent, in: Capsule())
            .shadow(color: Palette.accent.opacity(0.5), radius: 6, y: 2)
            .scaleEffect(badge ? 1 : 0.2)
            .opacity(badge ? 1 : 0)
            .offset(x: Space.section * 2.5, y: -Space.lg) // grid: ok the badge popping out of the jar
            .animation(Motion.celebrate, value: badge)
        }
        .accessibilityElement()
        .accessibilityLabel(badge ? "3 cards added to Anki" : "Honey jar")
    }

    private var jar: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(MascotPalette.zzz)
                .frame(width: Layout.tourJar.width * 0.6, height: Space.sm + Space.xs / 2)
            ZStack(alignment: .bottom) {
                RoundedRectangle.rounded(Radius.md).fill(Surface.card)
                GeometryReader { proxy in
                    Rectangle()
                        .fill(Palette.accent)
                        .frame(height: proxy.size.height * (0.3 + 0.2 * Double(landed)))
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .animation(Motion.appear, value: landed)
                }
                .clipShape(.rounded(Radius.md))
                RoundedRectangle.rounded(Radius.md).strokeBorder(Surface.hairline, lineWidth: 2)
            }
        }
    }
}

// MARK: - Three places

private struct TourPlaces: View {
    @State private var shown = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.lg) {
            StepTitle(title: "Your three places", detail: "Switch between them with the tabs at the top of the window.")
            HStack(alignment: .top, spacing: Space.md) {
                place(0, PageTab.mine, "Paste a show, song or screenshot. Review the new words, then add them to Anki in one click.") {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        HStack(spacing: 0) { Text("너무 "); marked("아련해"); Text("요") }
                        HStack(spacing: 0) { Text("그 "); marked("노래"); Text("가 들려") }
                    }
                    .font(.callout)
                }
                place(1, PageTab.grammar, "A trail of grammar lessons through Korea. Mark what you know and Kkul walks on; he spots grammar in your texts too.") {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        Label("-았/었-", systemImage: "checkmark.circle.fill")
                        Label("-(으)ㄹ 수 있다", systemImage: "checkmark.circle.fill")
                        Label("-아/어서", systemImage: "circle").foregroundStyle(.secondary)
                    }
                    .font(.callout)
                    .labelStyle(StatsIconLabelStyle())
                }
                place(2, PageTab.stats, "Your year as a honeycomb, your streaks, and how much everyday Korean you've added.") {
                    MiniHoneycomb()
                }
            }
        }
        .onAppear {
            if Motion.reduceMotion || Snapshot.isRunning { shown = true } else { withAnimation(Motion.appear) { shown = true } }
        }
    }

    private func marked(_ text: String) -> some View {
        Text(text).padding(.horizontal, Space.xs / 2).background(Surface.mark, in: .rounded(Radius.xs))
    }

    private func place<Art: View>(_ index: Int, _ tab: PageTab, _ detail: String, @ViewBuilder art: () -> Art) -> some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            art()
                .frame(maxWidth: .infinity, minHeight: Space.section * 2.5)
                .background(Surface.hover, in: .rounded(Radius.sm))
            Label(tab.title, systemImage: tab.symbol)
                .font(.headline)
                .labelStyle(StatsIconLabelStyle())
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .card()
        .opacity(shown ? 1 : 0)
        .offset(y: shown ? 0 : Space.lg) // grid: ok cards rising in
        .animation(Motion.appear.delay(Double(index) * 0.15), value: shown)
    }
}

/// Three weeks of the Stats honeycomb, for the places card.
private struct MiniHoneycomb: View {
    private let shades = [0, 1, 2, 3, 1, 0, 2, 4, 3, 1, 0, 2, 3, 1, 2, 4, 1, 0, 3, 2, 4]

    var body: some View {
        Canvas { context, size in
            let radius = Space.sm - 1
            for (index, shade) in shades.enumerated() {
                let column = index % 7, row = index / 7
                let center = CGPoint(x: size.width / 2 + (CGFloat(column) - 3) * radius * 1.6,
                                     y: size.height / 2 + (CGFloat(row) - 1) * radius * 1.75 + (column.isMultiple(of: 2) ? 0 : radius * 0.85))
                let path = Hexagon.path(center: center, radius: radius - 0.6, cornerRadius: radius * 0.28)
                context.fill(path, with: .color(shade == 0 ? Surface.heatEmpty : Surface.heat(shade)))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Japanese

private struct TourJapanese: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let reads = model.tour.readsJapanese
        VStack(alignment: .leading, spacing: Space.lg) {
            StepTitle(title: "Do you read Japanese?", detail: "Korean and Japanese share many words. A Japanese line can make cards click faster.")
            HStack(spacing: Space.md) {
                choice("Yes, add Japanese", "Cards show the Japanese word under the English meaning. Next, Kkul asks for a Korean–Japanese dictionary.",
                       selected: reads == true) { pick(true) }
                choice("No, English only", "You can turn it on later in Settings › Cards.", selected: reads == false) { pick(false) }
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Space.md) {
                Text("자세").font(.title2.weight(.bold))
                VStack(alignment: .leading, spacing: 0) {
                    Text("posture; position")
                    Text(reads == false ? "—" : "しせい【姿勢】").foregroundStyle(Palette.accentText)
                }
                Spacer()
                Text("Card preview").font(.caption).foregroundStyle(.secondary)
            }
            .padding(Space.md)
            .card()
            .opacity(reads == false ? 0.5 : 1)
            .animation(Motion.ui, value: reads)
        }
    }

    private func pick(_ reads: Bool) {
        model.tour.readsJapanese = reads
        model.addsJapanese = reads
    }

    private func choice(_ title: String, _ detail: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .buttonStyle(ChoiceCardStyle(isSelected: selected))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Dictionaries

private struct TourDictionaries: View {
    @Environment(AppModel.self) private var model
    @State private var showsDownloads = false

    private var library: DictionaryLibrary { model.library }
    private var tour: Tour { model.tour }
    private var found: [FoundDictionary] { model.previewsNoDictionaries ? [] : tour.found ?? [] }
    private var dictionaries: [DictionaryInfo] { model.previewsNoDictionaries ? [] : library.dictionaries }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            StepTitle(title: "Your dictionaries", detail: "Kkul looks words up in Yomichan or Yomitan dictionaries (.zip). You need at least one Korean–English dictionary: download one, or import your own.")
            if tour.readsJapanese == true, !model.hasJapaneseDictionary, !found.contains(where: { $0.guess.japanese }) {
                japaneseNote
            }
            if !library.jobs.isEmpty {
                importing
            } else if tour.isChoosing {
                chooser
            } else if !found.isEmpty {
                foundList
            }
            if !dictionaries.isEmpty {
                importedList
            }
            if found.isEmpty && dictionaries.isEmpty && library.jobs.isEmpty {
                HStack(alignment: .top, spacing: Space.md) {
                    downloadCard
                    dropZone
                }
                kinds
            } else if library.jobs.isEmpty {
                HStack(spacing: Space.sm) {
                    Button("Download Dictionaries…") { showsDownloads = true }
                        .help("Download free dictionaries from Kkul's selection")
                    Button("Add Other Dictionaries…") { library.chooseAndImport() }
                        .help("Choose more dictionary files (.zip)")
                }
            }
        }
        .task { await model.scanYomichanFolder() }
        .sheet(isPresented: $showsDownloads) { DownloadDictionariesSheet() }
        .onChange(of: library.dictionaries.count) { tour.cheer += 1 }
    }

    private var japaneseNote: some View {
        HStack(alignment: .top, spacing: Space.md) {
            Image(systemName: "character.bubble.ja")
                .font(.title2)
                .foregroundStyle(Palette.accentText)
            VStack(alignment: .leading, spacing: Space.xs) {
                Text("Add a Korean–Japanese dictionary").font(.headline)
                Text("You read Japanese, so cards can show the Japanese word, from a dictionary like KRDICT JP. You can also add it later in Settings › Dictionaries.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Choose Japanese Dictionary…") { library.chooseAndImport() }
                    .padding(.top, Space.xs)
            }
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Surface.hero, in: .rounded(Radius.md))
    }

    private var foundList: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            Text("Found in Documents › Yomichan › Yomichan Dictionaries › Korean")
                .font(.callout)
                .foregroundStyle(.secondary)
            rows(found.map { ($0.title, $0.guess, nil) })
            HStack(spacing: Space.sm) {
                let ready = found.filter { tour.chosen.contains($0.url) }
                Button(ready.count == found.count ? "Import All \(found.count)" : "Import \(ready.count)") { model.importChosenDictionaries() }
                    .buttonStyle(.honeyProminent)
                    .disabled(ready.isEmpty)
                Button("Choose Dictionaries…") { tour.isChoosing = true }
                    .help("Pick which of these to import")
            }
        }
    }

    private var chooser: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            Text("Kkul needs at least one with translations. The others add how common a word is and how to say it.")
                .font(.callout)
                .foregroundStyle(.secondary)
            VStack(spacing: 0) {
                ForEach(found) { item in
                    Toggle(isOn: Binding(get: { tour.chosen.contains(item.url) },
                                         set: { on in if on { tour.chosen.insert(item.url) } else { tour.chosen.remove(item.url) } })) {
                        HStack(spacing: Space.md) {
                            Text(item.title)
                            Spacer()
                            tag(item.guess)
                        }
                    }
                    .toggleStyle(.honeyCheckbox)
                    .padding(.horizontal, Space.md)
                    .padding(.vertical, Space.sm)
                }
            }
            .card()
            let count = found.filter { tour.chosen.contains($0.url) }.count
            HStack(spacing: Space.sm) {
                Button("Import \(count) \(count == 1 ? "Dictionary" : "Dictionaries")") { model.importChosenDictionaries() }
                    .buttonStyle(.honeyProminent)
                    .disabled(count == 0)
                Button("Back") { tour.isChoosing = false }
            }
        }
    }

    private var importing: some View {
        VStack(spacing: 0) {
            ForEach(library.jobs) { job in
                HStack(spacing: Space.md) {
                    Text(job.fileName).lineLimit(1).frame(width: Space.section * 5, alignment: .leading)
                    if let error = job.error {
                        Text(error).font(.callout).foregroundStyle(.red).lineLimit(2)
                    } else {
                        ProgressView(value: job.fraction).tint(Palette.accent)
                        Text(job.isWaiting ? "Waiting" : job.fraction.formatted(.percent.precision(.fractionLength(0))))
                            .font(.callout)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: Space.section * 2, alignment: .trailing)
                    }
                }
                .padding(.horizontal, Space.md)
                .padding(.vertical, Space.sm)
            }
        }
        .card()
    }

    private var importedList: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            Text("Ready to use").font(.callout).foregroundStyle(.secondary)
            rows(library.dictionaries.map { ($0.title, ($0.kind, $0.language == "ja"), "checkmark.circle.fill") })
        }
    }

    private func rows(_ items: [(String, (kind: DictionaryInfo.Kind, japanese: Bool), String?)]) -> some View {
        VStack(spacing: 0) {
            ForEach(items, id: \.0) { title, guess, symbol in
                HStack(spacing: Space.md) {
                    if let symbol { Image(systemName: symbol).foregroundStyle(Palette.levelBeginner) }
                    Text(title)
                    Spacer()
                    tag(guess)
                }
                .padding(.horizontal, Space.md)
                .padding(.vertical, Space.sm)
            }
        }
        .card()
    }

    private func tag(_ guess: (kind: DictionaryInfo.Kind, japanese: Bool)) -> some View {
        switch guess.kind {
        case .translations: KindTag(title: guess.japanese ? "Translations · Japanese" : "Translations", color: Palette.levelBeginner)
        case .frequency: KindTag(title: "Frequency", color: Palette.levelIntermediate)
        case .pronunciation: KindTag(title: "Pronunciation", color: Palette.levelAdvanced)
        }
    }

    /// The first of the two ways in: Kkul's selection of free dictionaries.
    private var downloadCard: some View {
        VStack(spacing: Space.sm) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.title)
                .foregroundStyle(Palette.accentText)
            Text("Download free dictionaries").font(.headline)
            Text("English, Japanese, frequency, pronunciation")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Choose Dictionaries…") { showsDownloads = true }
                .buttonStyle(.honeyProminent)
                .help("Pick from Kkul's selection of open dictionaries")
        }
        .padding(Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Surface.hero, in: .rounded(Radius.md))
    }

    /// The second: dictionaries the person already has.
    private var dropZone: some View {
        VStack(spacing: Space.sm) {
            DropletShape().fill(Palette.accent).frame(width: Space.lg, height: Space.lg + Space.xs)
            Text("Import your own").font(.headline)
            Text("Drop .zip files here, or")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("Choose Files…") { library.chooseAndImport() }
                .help("Choose Yomichan dictionary files (.zip)")
        }
        .padding(Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle.rounded(Radius.md).strokeBorder(Surface.hairline, style: StrokeStyle(lineWidth: 2, dash: [Space.sm, Space.xs]))
        }
        .dropDestination(for: URL.self) { urls, _ in
            library.importFiles(urls)
            return !urls.isEmpty
        }
    }

    private var kinds: some View {
        HStack(alignment: .top, spacing: Space.md) {
            VStack(alignment: .leading, spacing: Space.xs) {
                KindTag(title: "Translations", color: Palette.levelBeginner)
                Text("Needed. Gives each word its meanings, like KRDICT.").font(.callout)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: Space.xs) {
                HStack(spacing: Space.xs) {
                    KindTag(title: "Frequency", color: Palette.levelIntermediate)
                    KindTag(title: "Pronunciation", color: Palette.levelAdvanced)
                }
                Text("Optional. How common a word is, and how to say it.").font(.callout)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(Space.md)
        .card()
    }
}

// MARK: - Word reader

/// Standard or Kiwi (S-037, owner's pick "A · Two cards and an example", 2026-11-22): who each is
/// for, a real word they read differently, and Kiwi's download right under the choice.
private struct TourReader: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let reader = model.reader
        VStack(alignment: .leading, spacing: Space.lg) {
            StepTitle(title: "How should Kkul read words?", detail: "You can switch any time in Settings › Dictionaries.")
            HStack(spacing: Space.md) {
                choice(title: "Standard", badge: "Built in", prominent: false,
                       detail: "Kkul's own rules. Fast, tiny, ready now.",
                       points: ["Best for clean text: articles, lyrics, textbooks", "Nothing to download"],
                       selected: !reader.usesKiwi) { reader.usesKiwi = false }
                choice(title: "Kiwi", badge: "Recommended for subtitles and chats", prominent: true,
                       detail: "A smarter reader that looks at the whole sentence.",
                       points: ["Picks the right word when a form could be several", "Copes with missing spaces and casual spelling",
                                "One download, about 100 MB, then offline"],
                       selected: reader.usesKiwi) { reader.usesKiwi = true; model.tour.cheer += 1 }
            }
            .fixedSize(horizontal: false, vertical: true)
            ReaderExample()
            if reader.usesKiwi { KiwiDownloadRow() }
        }
        .animation(Motion.ui, value: reader.usesKiwi)
    }

    private func choice(title: String, badge: String, prominent: Bool, detail: String, points: [String],
                        selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Space.xs + Space.xs / 2) {
                HStack(spacing: Space.sm) {
                    Text(title).font(.headline)
                    Text(badge)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(prominent ? AnyShapeStyle(Palette.onAccent) : AnyShapeStyle(.secondary))
                        .padding(.horizontal, Space.sm)
                        .padding(.vertical, Space.xs / 2)
                        .background(prominent ? Palette.accent : Surface.hover, in: Capsule())
                }
                Text(detail).font(.callout).foregroundStyle(.secondary)
                ForEach(points, id: \.self) { point in
                    Label(point, systemImage: "circle.fill")
                        .labelStyle(BulletLabelStyle())
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(ChoiceCardStyle(isSelected: selected))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A small dot before each point.
private struct BulletLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.xs + Space.xs / 2) {
            configuration.icon.font(.system(size: Space.xs + 1)).foregroundStyle(.tertiary)
            configuration.title.fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// An irregular verb both readers see: 들으면 is 듣다 (listen), not 들다 (lift). Real results
/// from KiwiComparisonTests.
struct ReaderExample: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Space.sm) {
            HStack(spacing: 0) {
                Text("그 노래 ")
                Text("들으면").fontWeight(.semibold).padding(.horizontal, Space.xs / 2).background(Surface.mark, in: .rounded(Radius.xs))
                Text(" 아직도 눈물이 나")
            }
            .font(.title3)
            row("Standard", "들다 · lift", right: false)
            row("Kiwi", "듣다 · listen", right: true)
            Text("An irregular verb: 듣다 turns into 들으- before some endings.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
    }

    private func row(_ reader: String, _ reading: String, right: Bool) -> some View {
        HStack(spacing: Space.md) {
            Text(reader).font(.callout).foregroundStyle(.secondary).frame(width: Space.section * 3, alignment: .leading)
            Text(reading).font(.callout)
            Spacer()
            Image(systemName: right ? "checkmark" : "xmark")
                .font(.callout.weight(.bold))
                .foregroundStyle(right ? Palette.levelBeginner : Palette.levelAdvanced)
                .accessibilityLabel(right ? "right" : "wrong")
        }
    }
}

/// Kiwi's one-time download: progress while it runs (Continue keeps working), ready, or a
/// failure with Try Again. Kkul reads with Standard until it's ready.
struct KiwiDownloadRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let reader = model.reader
        HStack(spacing: Space.md) {
            switch reader.state {
            case .downloading(let fraction):
                Text("Downloading Kiwi · \(Int(fraction * 100)) of 100 MB")
                    .font(.callout)
                    .monospacedDigit()
                ProgressView(value: fraction).tint(Palette.accent)
                Text("You can keep going").font(.callout).foregroundStyle(.secondary)
            case .loading, .notDownloaded:
                ProgressView().controlSize(.small)
                Text("Getting Kiwi ready…").font(.callout)
                Spacer()
            case .ready:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.levelBeginner)
                Text("Kiwi is ready. Kkul reads with Kiwi from now on.").font(.callout)
                Spacer()
            case .failed(let reason):
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.levelAdvanced)
                Text(reason).font(.callout).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Try Again") { reader.retry() }
            }
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

#if PRIVATE_COURSE
// MARK: - Grammar

private struct TourGrammar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var tour = model.tour
        VStack(alignment: .leading, spacing: Space.lg) {
            StepTitle(title: "Grammar courses", detail: "Kkul has two. Keep only the official list, or both.")
            HStack(spacing: Space.md) {
                choice("Official list only", "The 336 points of Korea's national standard curriculum (NIKL), from Beginner 1 to Advanced 2.",
                       selected: tour.grammarChoice == .official) { tour.grammarChoice = .official }
                choice("Both courses", "The official list, plus \(CourseNames.name): \(CourseNames.pitch)",
                       selected: tour.grammarChoice == .both) { tour.grammarChoice = .both }
            }
            .fixedSize(horizontal: false, vertical: true)
            .keyframeAnimator(initialValue: 0.0, trigger: tour.nudge) { content, x in
                content.offset(x: x) // grid: ok a shake
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(-8, duration: 0.08)
                    CubicKeyframe(8, duration: 0.08)
                    CubicKeyframe(-5, duration: 0.08)
                    CubicKeyframe(3, duration: 0.08)
                    CubicKeyframe(0, duration: 0.08)
                }
            }
            if tour.grammarChoice == .both {
                VStack(alignment: .leading, spacing: Space.sm) {
                    HStack {
                        Text("How far are you in \(CourseNames.shortName)'s course?").font(.headline)
                        Spacer()
                        Text(Self.videoTitle(tour.courseLesson))
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(Palette.accentText)
                            .monospacedDigit()
                    }
                    Slider(value: Binding(get: { Double(tour.courseLesson) }, set: { tour.courseLesson = Int($0.rounded()) }), in: 9...100)
                        .tint(Palette.accent)
                        .accessibilityLabel("Last \(CourseNames.shortName) video you watched")
                        .accessibilityValue(Self.videoTitle(tour.courseLesson))
                    Text(tour.courseLesson <= 9 ? "Kkul starts you at video 10, the first grammar lesson."
                         : "Kkul marks the grammar of videos 10–\(tour.courseLesson) as Known. You can change any mark later.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(Space.md)
                .card()
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(Motion.ui, value: tour.grammarChoice)
    }

    /// "Video 29 · Can and Can't", or "I haven't started".
    static func videoTitle(_ video: Int) -> String {
        guard video >= 10 else { return "I haven't started" }
        return "Video \(video) · \(GrammarCatalog.beginner.lessonTitles[video] ?? "")"
    }

    private func choice(_ title: String, _ detail: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .buttonStyle(ChoiceCardStyle(isSelected: selected))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
#endif

// MARK: - Pictures and audio

private struct TourMedia: View {
    @Environment(AppModel.self) private var model
    @State private var voices: [String] = []

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: Space.md) {
            StepTitle(title: "Pictures and audio", detail: "Each card can show a picture and say the word out loud.")
            VStack(alignment: .leading, spacing: Space.md) {
                HStack(spacing: Space.md) {
                    Image(systemName: "photo.fill")
                        .font(.title3)
                        .foregroundStyle(Palette.accentText)
                        .frame(width: Space.section + Space.sm, height: Space.section)
                        .background(Surface.hero, in: .rounded(Radius.sm))
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Pictures").font(.headline)
                        Text("The top Pixabay photo for each word. Needs a free Pixabay key.").font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("Pictures", isOn: $model.addsPictures).toggleStyle(.switch).labelsHidden().tint(Palette.accent)
                }
                if model.addsPictures {
                    HStack(spacing: Space.sm) {
                        SecureField("Pixabay API key", text: $model.pixabayKey)
                            .textFieldStyle(.roundedBorder)
                        Link("Get a Free Key", destination: PictureFinder.signUpURL)
                            .foregroundStyle(Palette.accentText)
                            .help("Make a free Pixabay account; your key is on the API page")
                    }
                }
            }
            .padding(Space.md)
            .card()
            VStack(alignment: .leading, spacing: Space.md) {
                HStack(spacing: Space.md) {
                    Button {
                        Speaker.speak("안녕하세요. 한국어를 공부해요.", voice: model.voice)
                        model.tour.cheer += 1
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.title3)
                            .foregroundStyle(Palette.accentText)
                            .frame(width: Space.section + Space.sm, height: Space.section)
                            .background(Surface.hero, in: .rounded(Radius.sm))
                    }
                    .buttonStyle(.plain)
                    .help("Hear the voice")
                    .accessibilityLabel("Play the voice")
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Audio").font(.headline)
                        Text("Spoken by your Mac's Korean voice. Works offline.").font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle("Audio", isOn: $model.addsAudio).toggleStyle(.switch).labelsHidden().tint(Palette.accent)
                }
                if model.addsAudio {
                    HStack(spacing: Space.sm) {
                        Picker("Voice", selection: $model.voice) {
                            ForEach(voices.isEmpty ? [model.voice] : voices, id: \.self) { Text($0).tag($0) }
                        }
                        .pickerStyle(.menu)
                        .fixedSize()
                        Button("Play Sample") {
                            Speaker.speak("안녕하세요. 한국어를 공부해요.", voice: model.voice)
                            model.tour.cheer += 1
                        }
                        Spacer()
                        Button("Get More Voices…") {
                            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?SpokenContent")!)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Palette.accentText)
                        .help("Download better Korean voices in System Settings > Accessibility > Spoken Content")
                    }
                }
            }
            .padding(Space.md)
            .card()
        }
        .animation(Motion.ui, value: model.addsPictures)
        .animation(Motion.ui, value: model.addsAudio)
        .task { voices = await Task.detached { SpeechAudio.koreanVoices() }.value }
    }
}

// MARK: - Anki

/// A checklist that ticks itself: Kkul checks Anki every two seconds while this step shows.
private struct TourAnki: View {
    @Environment(AppModel.self) private var model
    @State private var copied = false

    var body: some View {
        let anki = model.anki
        let connected = anki.state.isConnected
        let open = connected || anki.state == .addOnMissing
        let installed = open || anki.isAnkiInstalled
        let done = [installed, open, connected, connected]
        let current = done.firstIndex(of: false) ?? 4
        VStack(alignment: .leading, spacing: Space.sm) {
            StepTitle(title: "Connect Anki", detail: "Your cards live in Anki. This checklist ticks itself as you go.")
            item(0, current: current, done: done[0], title: "Anki is installed",
                 detail: installed ? "Kkul found Anki on this Mac." : "Anki is free. Download it, then come back.") {
                Link("Get Anki", destination: URL(string: "https://apps.ankiweb.net")!)
                    .buttonStyle(.honeyProminent)
            }
            item(1, current: current, done: done[1], title: "Open Anki",
                 detail: "Kkul adds cards through Anki, so keep it open while you mine.") {
                Button("Open Anki") { anki.openAnki() }
                    .buttonStyle(.honeyProminent)
            }
            item(2, current: current, done: done[2], title: "Add AnkiConnect",
                 detail: "In Anki choose Tools › Add-ons › Get Add-ons, enter \(AnkiConnect.addOnCode), then restart Anki.") {
                Button(copied ? "Copied" : "Copy Code") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(AnkiConnect.addOnCode, forType: .string)
                    copied = true
                }
                .help("Copy the add-on code \(AnkiConnect.addOnCode)")
            }
            item(3, current: current, done: done[3], title: "Connected",
                 detail: "Kkul checks every few seconds, so there's nothing to press.") { EmptyView() }
        }
        .task {
            guard !Snapshot.isRunning else { return }
            while !Task.isCancelled {
                await model.anki.check()
                try? await Task.sleep(for: .seconds(2))
            }
        }
        .onChange(of: connected) { if connected { model.tour.cheer += 1 } }
    }

    private func item<Action: View>(_ index: Int, current: Int, done: Bool, title: String, detail: String,
                                    @ViewBuilder action: () -> Action) -> some View {
        HStack(spacing: Space.md) {
            ZStack {
                if done {
                    Circle().fill(Palette.levelBeginner)
                    Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(Palette.ink)
                } else {
                    Circle().strokeBorder(index == current ? Palette.accent : Surface.hairline, lineWidth: 2)
                    if index == current { Circle().fill(Palette.accent).padding(Space.xs + Space.xs / 2) }
                }
            }
            .frame(width: Space.xxl, height: Space.xxl)
            .animation(Motion.celebrate, value: done)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Space.sm)
            if index == current && !done { action() }
        }
        .padding(Space.md)
        .card()
        .opacity(index > current ? 0.6 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityValue(done ? "Done" : index == current ? "Next" : "Not yet")
    }
}

// MARK: - Look up anywhere

/// Hover Lookup, the two permissions it needs and why, and staying in the menu bar
/// (S-036, S-038; owner's pick "A · One step", 2026-11-22).
private struct TourLookup: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let lookup = model.lookup
        @Bindable var app = model
        VStack(alignment: .leading, spacing: Space.md) {
            StepTitle(title: "Look up words anywhere", detail: "Read a Korean site, a chat or subtitles, and hold Shift.")
            VStack(alignment: .leading, spacing: Space.md) {
                row(symbol: "text.magnifyingglass", title: "Hover Lookup",
                    detail: "Hold Shift on its own and point at Korean in any app: the honey drop shows the word, and A adds it to Anki.",
                    isOn: Binding(get: { lookup.isEnabled }, set: { on in
                        lookup.isEnabled = on
                        if on, !lookup.hasAccessibility { lookup.askForAccessibility() }
                    }))
                permission(granted: lookup.hasAccessibility, name: "Accessibility",
                           why: "Lets Kkul notice the Shift key and read the word under your pointer in other apps. Kkul only reads while you hold Shift, and nothing leaves your Mac.",
                           ask: lookup.askForAccessibility, pane: "Privacy_Accessibility")
                    .opacity(lookup.isEnabled ? 1 : 0.5)
                Divider()
                row(symbol: "captions.bubble", title: "Also read subtitles and pictures",
                    detail: "For video subtitles and images, where the words are pixels, not text.",
                    isOn: Binding(get: { lookup.readsScreen }, set: { on in
                        lookup.readsScreen = on
                        if on, !lookup.hasScreenRecording { lookup.askForScreenRecording() }
                    }))
                    .disabled(!lookup.isEnabled)
                permission(granted: lookup.hasScreenRecording, name: "Screen Recording",
                           why: "Kkul reads only a small strip around the pointer, on your Mac, while you hold Shift. It never records or saves your screen. macOS may ask you to reopen Kkul after allowing it.",
                           ask: lookup.askForScreenRecording, pane: "Privacy_ScreenCapture")
                    .opacity(lookup.isEnabled && lookup.readsScreen ? 1 : 0.5)
            }
            .padding(Space.md)
            .card()

            VStack(alignment: .leading, spacing: Space.md) {
                row(symbol: "menubar.rectangle", title: "Keep Kkul in the menu bar",
                    detail: "Closing the window keeps lookup working. Kkul leaves the Dock and waits in the menu bar.",
                    isOn: $app.keepsInMenuBar)
                row(symbol: "power", title: "Open at login",
                    detail: "Lookup is ready after you restart your Mac.",
                    isOn: Binding(get: { Background.opensAtLogin }, set: { Background.opensAtLogin = $0; model.tour.cheer += 1 }))
                HStack(spacing: Space.sm) {
                    Text("In the menu bar:").font(.caption).foregroundStyle(.secondary)
                    HStack(spacing: Space.sm) {
                        Image(nsImage: MenuBarIcon.image(on: true))
                        Image(systemName: "battery.75percent")
                        Text("17:40").font(.caption)
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, Space.sm)
                    .padding(.vertical, Space.xs / 2)
                    .background(Surface.hover, in: .rounded(Radius.xs))
                }
            }
            .padding(Space.md)
            .card()
            .disabled(!lookup.isEnabled)
            .opacity(lookup.isEnabled ? 1 : 0.5)
        }
        .task {
            // Notice permissions granted in System Settings without a click here.
            while !Task.isCancelled {
                lookup.refreshPermissions()
                try? await Task.sleep(for: .seconds(1.5))
            }
        }
        .animation(Motion.ui, value: lookup.isEnabled)
    }

    private func row(symbol: String, title: String, detail: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: Space.md) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Palette.accentText)
                .frame(width: Space.section + Space.xs, height: Space.section + Space.xs)
                .background(Surface.hero, in: .rounded(Radius.sm))
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Space.md)
            Toggle(title, isOn: isOn).toggleStyle(.switch).labelsHidden().tint(Palette.accent)
        }
    }

    /// Why macOS asks, and whether it's allowed yet.
    private func permission(granted: Bool, name: String, why: String, ask: @escaping () -> Void, pane: String) -> some View {
        HStack(alignment: .top, spacing: Space.sm) {
            Image(systemName: granted ? "checkmark.circle.fill" : "lock.circle")
                .foregroundStyle(granted ? Palette.levelBeginner : Palette.accentText)
            VStack(alignment: .leading, spacing: Space.xs / 2) {
                Text(granted ? "\(name) allowed" : "Why Kkul asks for \(name)").font(.callout.weight(.semibold))
                Text(why).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Space.sm)
            if !granted {
                Button("Allow…") {
                    ask()
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!)
                }
                .controlSize(.small)
                .help("Open System Settings to allow \(name) for Kkul")
            }
        }
        .padding(.leading, Space.section + Space.xs + Space.md)
    }
}

// MARK: - Decks

private struct TourDecks: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var anki = model.anki
        @Bindable var tour = model.tour
        VStack(alignment: .leading, spacing: Space.lg) {
            StepTitle(title: "Where should cards go?", detail: "Pick any deck from your Anki, or make a new one. Kkul also looks there for words you already have.")
            HStack(alignment: .top, spacing: Space.lg) {
                VStack(alignment: .leading, spacing: 0) {
                    if tour.deckNames.isEmpty {
                        VStack(alignment: .leading, spacing: Space.sm) {
                            TextField("Deck", text: $anki.parentDeck)
                                .textFieldStyle(.roundedBorder)
                            Text("Open Anki to pick from your own decks.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .padding(Space.md)
                    } else {
                        ForEach(tour.deckNames, id: \.self) { name in deckRow(name) }
                        if tour.isAddingDeck {
                            HStack(spacing: Space.sm) {
                                TextField("New deck", text: $tour.newDeckName)
                                    .textFieldStyle(.roundedBorder)
                                    .onSubmit(addDeck)
                                Button("Add", action: addDeck)
                                    .disabled(tour.newDeckName.trimmingCharacters(in: .whitespaces).isEmpty)
                            }
                            .padding(Space.sm)
                        } else {
                            Button {
                                tour.isAddingDeck = true
                            } label: {
                                Label("New Deck…", systemImage: "plus")
                                    .padding(.horizontal, Space.md)
                                    .padding(.vertical, Space.sm)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Palette.accentText)
                        }
                    }
                }
                .padding(.vertical, Space.xs)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
                VStack(alignment: .leading, spacing: Space.md) {
                    LabeledContent("Kkul's folder") {
                        TextField("None", text: $anki.folderDeck)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: Space.section * 4)
                    }
                    Toggle("Sort by level", isOn: $anki.splitsByLevel)
                        .toggleStyle(.switch)
                        .tint(Palette.accent)
                    preview
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .task(id: model.anki.state.isConnected) { await model.loadDeckNames() }
    }

    private func deckRow(_ name: String) -> some View {
        let parts = name.components(separatedBy: "::")
        let selected = model.anki.parentDeck == name
        return Button {
            model.anki.parentDeck = name
        } label: {
            HStack(spacing: Space.sm) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(selected ? AnyShapeStyle(Palette.accent) : AnyShapeStyle(.secondary))
                Text(parts.last ?? name)
            }
            .padding(.leading, Space.md + CGFloat(parts.count - 1) * Space.lg)
            .padding(.trailing, Space.md)
            .padding(.vertical, Space.xs + Space.xs / 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(selected ? Surface.hero : .clear, in: .rounded(Radius.sm))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, Space.xs)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func addDeck() {
        let name = model.tour.newDeckName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        if !model.tour.deckNames.contains(name) { model.tour.deckNames.append(name) }
        model.anki.parentDeck = name
        model.tour.newDeckName = ""
        model.tour.isAddingDeck = false
    }

    /// Where cards will land, as a little tree.
    private var preview: some View {
        let anki = model.anki
        var rows: [(String, Bool)] = []
        let parts = AnkiLink.join([anki.parentDeck]).components(separatedBy: "::").filter { !$0.isEmpty }
        for (index, part) in parts.enumerated() {
            rows.append((String(repeating: "   ", count: max(0, index - 1)) + (index > 0 ? "└ " : "") + part, false))
        }
        var depth = parts.count
        let folder = anki.folderDeck.trimmingCharacters(in: .whitespaces)
        if !folder.isEmpty {
            rows.append((String(repeating: "   ", count: max(0, depth - 1)) + "└ " + folder, false))
            depth += 1
        }
        let indent = String(repeating: "   ", count: max(0, depth - 1))
        let leaves = anki.splitsByLevel ? WordLevel.allCases.map(\.deckName) + [anki.grammarDeckName] : ["every new card", anki.grammarDeckName]
        for (index, leaf) in leaves.enumerated() {
            rows.append((indent + (index == leaves.count - 1 ? "└ " : "├ ") + leaf, true))
        }
        return VStack(alignment: .leading, spacing: Space.xs / 2) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                Text(row.0)
                    .font(.callout.monospaced().weight(row.1 ? .semibold : .regular))
                    .foregroundStyle(row.1 ? AnyShapeStyle(Palette.accentText) : AnyShapeStyle(.primary))
            }
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Where cards go")
    }
}

// MARK: - All set

/// Small tips under the proud drop on the last screen.
struct DoneTips: View {
    var body: some View {
        HStack(spacing: Space.md) {
            tip("text.cursor", "Select Korean in any app, then Services › Mine in Kkul.")
            tip("text.magnifyingglass", "Hold Shift over Korean in any app to look it up. Turn it on in Settings › Lookup.")
            tip("questionmark.circle", "Replay this tour any time from Help › Kkul Tour.")
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: Layout.tourContent)
    }

    private func tip(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: Space.sm) {
            Image(systemName: symbol).foregroundStyle(Palette.accentText)
            Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(Space.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
    }
}
