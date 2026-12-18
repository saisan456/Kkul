# Kkul — Handoff

Read this first if you are a new Claude session picking up Kkul. It sums up
what the app is, why it looks the way it does, everything built so far, how
to work in this repo, and what's next. Last updated 2026-11-22, after the Stats tab
(M7 in `docs/STORIES.md`).

Read next: `CLAUDE.md` (repo rules), `docs/BRIEF.md` (the one-page plan),
`design/DESIGN-SYSTEM.md` (design tokens and rules), and `docs/STORIES.md`
(the backlog, with acceptance criteria).

---

## 1. What Kkul is

**Kkul (꿀, "honey")** is a native macOS app for one Korean learner, the
owner. You paste Korean text (subtitles, lyrics, articles, a screenshot),
and Kkul finds every word you don't have in Anki yet and turns each one into
a finished flashcard: translation, audio, example sentence, picture and
pronunciation. It also teaches grammar from NIKL's official list, along a
trail through Korea.

- It replaces looking words up one by one in Yomichan and making Anki cards
  by hand.
- Bundle id `com.sai.kkul`. It's a Swift package with no Xcode project, built
  by `./build.sh` and installed to `~/Applications/Kkul.app`.
- SwiftUI on macOS 26 (Liquid Glass), runs on Intel and Apple Silicon.
  Don't assume Homebrew; tools come with macOS or are fetched by a script.
- Local SwiftData store. There's no server and no account. It works offline,
  except for pictures from Pixabay.
- Built with the **bama** Claude Code plugin. Its skills cover every step:
  mac-design, design-system, layout-grid, ux-design, swift-swiftui,
  build-and-verify, test-mac-app, app-icon, improve-loop and others.

## 2. Philosophy

**Product**
- **One job, done fully:** paste text, review, then one click puts finished
  cards in Anki. Kkul only *adds* cards (plus undoing its own adds), and
  never edits your other notes.
- **Review before adding:** every new word starts checked, so mistakes from
  the word finder can be unticked. Kkul never adds silently.
- **Offline and yours:** translations come only from the owner's own
  Yomichan dictionaries. There's no AI or online translation.
- **English first, Japanese second:** English (KRDICT) picks the words and
  gives the main translation. KRDICT JP only adds a Japanese line (しせい【姿勢】).
- **Keyboard-complete:** every action has a menu item and a shortcut.

**Design** (in the owner's words): "Apple-like and clean, but **warm,
inviting, and fun**", with fun but quick animations that stay functional and
consistent.
- It's a Mac app first: Apple's toolbar, controls, type and window chrome.
  Honey is the theme.
- **Fun never costs speed:** a reward plays while the next action is already
  possible.
- The look is original. The owner dropped Kimchi Reader as a reference.

## 3. The owner's taste (important, learned over many rounds)

- Likes daring, saturated warm colors. Dislikes white, low contrast, and
  **anything greenish or olive**.
- **Browns must be solid colors.** Never put a white or black overlay at low
  opacity over brown, not even in HTML mockups: it reads as a "new greenish
  tone", and the owner rejected it. Likewise a yellow or gold film over gray
  looks "moldy".
- Judges by eye on real screenshots. **Before big visual changes, show
  options on a style board** (an HTML artifact with labeled options A, B, C…),
  let them pick, then build.
- Rejected ideas (don't propose them again):
  - one-line dense grammar rows
  - details opening inside a row
  - the three-column sidebar layout ("wastes space")
- Icon dislikes: a hair curl, a big shine near the eye, a sharp tip, an egg
  shape, and gradient "modern" shading. They preferred flat cel shading in the
  Duolingo style.
- Wants a push notification when work finishes and their input or a decision
  is needed. Don't send one for routine progress.
- Main language English, second Japanese.
- Their dictionaries are in
  `~/Documents/Yomichan/Yomichan Dictionaries/Korean`. The
  "Yomichan Dictionaries.zip" there is a Japanese bundle.

## 4. How it works (features)

**Mining**
- Text is split into words, and conjugation is undone with Yomitan's Korean
  deinflection rules (converted by `tools/gen-korean-rules.py`).
- Particles may follow only nouns, and only forms an enabled dictionary
  contains are kept.
- Ties go to the easier KRDICT level, then the word as written, then the more
  common word.

**Levels and decks**
- Level comes from KRDICT 초급/중급/고급 first. Otherwise from CC100 frequency
  rank: up to 3,000 is Beginner, up to 10,000 is Intermediate, the rest is
  Advanced.
- Cards go into the decks `Korean::Kkul::1 Beginner`, `2 Intermediate` and
  `3 Advanced`. Deck names can be changed in Settings.

**Duplicates**
- One AnkiConnect `findNotes` on `deck:"Korean"` (subdecks included), then
  `notesInfo` in batches of 500.
- HTML in fields is ignored when matching.

**Note type `Kkul Korean`**
- Fields: Korean, Audio, Translation, Japanese, ShortTranslation, Sentence,
  Picture, Pronunciation, Level.
- Card 1 is Korean → meaning. Card 2 is the reverse: ShortTranslation →
  Korean.

**Rich cards**
- Audio is the macOS Korean voice Yuna, rendered offline to `.m4a`.
- The picture is the top Pixabay result. The key is stored in the Keychain.
- Pronunciation is IPA.

**Other features**
- Change a word's level, edit its short translation, or untick it; unticked
  words are remembered as Skipped.
- Drag dictionaries to set priority.
- Revisit past sessions ("texts").
- Keyboard-only mining.
- Mine selected text from any app (Services).
- Subtitle files are stripped on paste.
- Find words in pictures (Vision OCR).
- A first-run setup walkthrough.
- **Remove from Anki** (undo an add) for words and grammar, with a
  confirmation.

**Grammar**
- The **Official (NIKL)** list has all 336 items of 국제 통용 한국어 표준
  교육과정, levels 1–6, each with a full page. They can be marked learning or
  known, sent to Anki as grammar cards, and are detected in mined text.
  - The list is generated by `tools/nikl/gen-official-list.py` into
    `OfficialGrammarList.swift`; the explanations in `OfficialGrammar1-6.swift`
    are written for Kkul.
  - Every entry carries its own full text.
- The owner wants context notes in every entry: casual vs formal, which
  persons it's used with, and which form is more common.
- **The trail** (2026-11-25): the Grammar tab is a Duolingo-style trail
  through six regions (Seoul, Bukhansan, Jeonju, Gyeongju, Busan, Jeju), one
  long scroll.
  - Level = region, each lesson cut into groups of about 5 points.
    Logic in `Sources/KkulKit/Grammar/Trail.swift` (tested).
  - A checkpoint is done when every point is Known; they open in order and
    Kkul stands, pressed in, on the first one that isn't done. The ring around
    him fills with the lesson's known points. Each region ends in a stamp.
  - Clicking a checkpoint pops up its card; Start/Continue/Review opens the
    lesson page (its points beside the point page, Back to Trail ⌘[ or Esc).
    ⌘F search floats over the trail; a match walks to its checkpoint.
    Show Current Checkpoint is ⇧⌘J and the location button in the toolbar.
  - The scenes are the approved boards in `Inspiration/grammar-trail`.
    `tools/trail/make-art.py` cuts each board's checkpoints out and makes a
    repeatable ground strip from the props wholly inside its ground, into
    `Resources/Trail/` (light and dark PNGs at 2x); `build.sh` copies them
    into the app. Checkpoints and the trail Kkul are SwiftUI
    (`Grammar/Trail/`). Rerun the tool after changing a board.
  - **Wide regions:** the owner wants every region's art to fill a MacBook
    screen. A wide board is 1760 wide with `viewBox="-540 0 1760 1400"`, so the
    approved 680 board keeps its coordinates in the middle and new scenery
    carries on to both sides. The app shows art at 1:1, centered on the trail
    column, cropped at the window's sides, with the same rounded corners as the 680 boards. Done:
    Seoul (`tools/trail/seoul-wide.py`: Yeouido west, Jamsil east) and
    Bukhansan (`tools/trail/bukhansan-wide.py`: Dobongsan north, Bibong south) and
    Jeonju (`tools/trail/jeonju-wide.py`: Gaeksa and Nambu Market west, Jaman
    and Jeonjucheon east; it copies the board's own hanok rows out to both edges) and
    Gyeongju (`tools/trail/gyeongju-wide.py`: Namsan and Woljeonggyo west,
    Donggung, Wolji and Bunhwangsa east) and
    Busan (`tools/trail/busan-wide.py`: a mirrored Gamcheon hill and the port west,
    Dalmaji's sky capsules and Haedong Yonggungsa east) and
    Jeju (`tools/trail/jeju-wide.py`: Seopjikoji south, the northeast coast's
    oreum and wind turbines north). Every region is wide now.
    Keep side props in the outer thirds and wrap each one in a `<g>` so the
    ground strip keeps or drops it whole.

**Two builds** (2026-12-17, for the open-source release)
- Kkul is GPL-3.0 and ships official-only. The owner also keeps a private
  grammar course for personal use in `Private/` (git-ignored, never in this
  repo or a release; its own notes are in `Private/NOTES.md`).
- `Package.swift` builds that folder in, and defines the private-course
  compile flag, only when it exists and `KKUL_OFFICIAL_ONLY` isn't set. Code
  for the private course sits behind that flag; everything else must work
  without it.
- `./build.sh` builds whatever the checkout has; `./build.sh --official` (own
  build folder) and `./build.sh --release` (always) build official-only and
  fail if the binary still names the private course.
  `KKUL_APP=…` installs elsewhere; `tools/snap.sh` and `tools/selftest.sh` take
  `KKUL_APP` too, and snap takes `KKUL_SHOTS`/`KKUL_STORE`.
- After grammar changes, check the official-only build: `KKUL_OFFICIAL_ONLY=1
  swift test …`, and a self-test and snapshots of an `--official` build.

**Anki connection**
- AnkiConnect at `http://127.0.0.1:8765`, version 6 or later (add-on code
  `2055492159`).
- The status shows in the toolbar, with a one-line fix for each problem.
- **Open Anki in Background** (Review page, Review menu ⌥⌘A, and an opt-in
  Settings > Anki toggle at launch) starts Anki hidden and keeps hiding it for a
  few seconds: Anki activates itself on launch even with `activates = false`.
  Anki's bundle id is `net.ankiweb.anki` (older builds `net.ankiweb.dtop`);
  both live in `AnkiLaunch.bundleIDs`.

## 5. Code map

| Path | Holds |
| --- | --- |
| `Sources/Kkul/App.swift` | the window, menus (Mine ⇧⌘M, Grammar, Stats ⇧⌘S, Recent Texts ⇧⌘Y, All Texts… ⌘Y), the database location |
| `Sources/Kkul/ContentView.swift` | no split view: switches on `model.page`, toolbar tabs and Anki status, the All Texts sheet |
| `Sources/Kkul/Models.swift` | `AppModel`, `Page` (mine, grammar, grammarOfficial, stats), `PageTab` (mine, grammar, stats), `StudyEvent` (the study log), `Sessions.symbol` |
| `Sources/Kkul/Onboarding/` | the welcome tour: `Tour` (steps, answers, actions), OnboardingView (layout A), TourSteps, TourParts (bubble, progress, pressable buttons, confetti), WhatsNew and first-visit tips |
| `Sources/Kkul/HoverLookup/` | Shift-hover lookup: `HoverLookup` (key tap, pointer, lookups, actions), ScreenText (accessibility text and screen reading), LookupPanels (popup and underline), LookupAdd, LookupSettings |
| `Sources/Kkul/Stats/` | StudyLog (writes and backfills the log), StatsPage and `StatsStore`, StatTiles, ActivityGrid (honeycomb), KnowledgeCards (Vocabulary, Grammar), MilestonesCard |
| `Sources/Kkul/Mine/` | MinePage (main area and `WordInspector`), word list and rows, AddToAnki, pictures, OCR, GetStarted |
| `Sources/Kkul/Grammar/` | GrammarPage (trail or lesson page, search), GrammarActions; `Trail/` the trail page, its art and actions |
| `Sources/Kkul/Sessions/SessionViews.swift` | clock button popover (latest 6 texts), AllSessionsSheet, SessionsList |
| `Sources/Kkul/Dictionaries/` | DictionariesSettings (lives in Settings > Dictionaries), DictionaryLibrary |
| `Sources/Kkul/Anki/` | AnkiLink, status views, card settings, Keychain |
| `Sources/Kkul/SettingsView.swift` | tabs: Anki, Cards, Dictionaries, Appearance |
| `Sources/Kkul/UI/` | design tokens: Theme, Surfaces, Radius, Layout, Motion, Grid, Components (`.honey` buttons), PageTabs, WindowBehavior, AppearanceSettings |
| `Sources/Kkul/Snapshot.swift`, `SelfTest.swift`, `SeedData.swift` | snapshot states, in-app self-test, sample data |
| `Sources/KkulKit/` | logic with no SwiftUI (deinflection, card making, grammar catalogs, `StudyStats`). Tests in `Tests/KkulKitTests/` |
| `Icon/AppIcon.icon` | Icon Composer file (icon.json plus SVG layers) |
| `tools/` | snap.sh, selftest.sh, grid-lint.sh, check-layout.swift, make_icon.sh, icon_review.sh, fake-anki.py, nikl/, gen-korean-rules.py |
| `docs/` | BRIEF, STORIES, GLOSSARY, FIXLOG, an architecture review |

## 6. How to work in this repo (rules)

- Build and install with `./build.sh`. Add `--open` to restart the app.
  Fix warnings.
- Unit tests: `swift test --scratch-path ~/Library/Developer/Kkul/test-build`
  (64 pass).
- Self-test: `tools/selftest.sh` (73 checks pass).
- Snapshots after every UI change: `tools/snap.sh` writes
  `/tmp/Kkul-shots/<page>-light/dark.png`. Look at both modes.
  `APP_SNAPSHOT_PAGES=…` limits the pages.
  - Snapshots run as an *inactive* window, so selection shows gray rather
    than honey.
- Grid checks: `tools/grid-lint.sh` and
  `swift tools/check-layout.swift /tmp/Kkul-shots/*-layout.json` must both
  print PASS.
- **Safety:**
  - Never test against the real database in
    `~/Library/Application Support/Kkul/`, or against the owner's real Anki.
    Use `tools/fake-anki.py`.
  - Snapshots, seed data and the self-test refuse to run without `APP_STORE`
    in /tmp.
- **Commit after each working change**, with a message that says what the user
  can now do. End with `Co-Authored-By: Claude …`.
- Design: tokens only (Surface, Radius, Layout, Motion, Space, Palette,
  `.honey` / `.honeyProminent`). Never raw colors, radii, widths or
  durations.
- Every action needs a menu item and a shortcut. Use `Label` for icon and text
  pairs, SF Symbols for icons, and `ContentUnavailableView` for empty states.
- Keep the owner's email out of anything sent to outside services.

## 7. The current look (design system)

**Accent**
- Honey `#F5A014` (light `#FFCB6B`, deep `#9A5800`), with dark ink text on
  honey fills.
- It's also compiled as macOS `AccentColor`, so system selection and
  Settings tabs are honey.
- Honey shows while the Mac's accent is Multicolor, or when picked in
  Settings > Appearance. The same tab picks System, Light or Dark.

**Surfaces** (`UI/Surfaces.swift`, all solid colors)

| Token | Light | Dark |
| --- | --- | --- |
| canvas (the cream sheet) | `#F2E0BE` | `#1F1915` |
| card | `#F9EED8` | `#332822` |
| hover | `#EBD6AE` | `#3A2D24` |
| hero | `#F0CF8E` | `#43301C` |
| hairline | `#DCC59D` | `#43362C` |
| **frame** (espresso) | `#62493A` | `#3A2D24` |
| frameTrack | `#4E3B2D` | `#2A211B` |

**Window layout** (built 2026-11-21)
- No sidebar. **Icon tabs in the toolbar** (Mine, Grammar) on a honey pill
  that glides between them (`UI/PageTabs.swift`).
- Anki status sits on the left of the toolbar. On **Mine only**, a clock
  button on the right opens recent texts, with All Texts in a sheet.
- Dictionaries moved into Settings.
- The window is an **espresso frame** (`.espressoFrame()`), and each column
  sits on it as a raised **cream sheet** (`.pageSheet()`), "like paper on a
  wooden desk".
- Mine keeps its right inspector, as its own sheet.
- Minimum window size 680 × 480.

**Buttons**
- `.honey` is a raised cream pill and the default on pages.
- `.honeyProminent` is solid honey with a glow: one per page.
- Toolbar buttons stay `.automatic`.

**Other colors**
- Level badges: green Beginner, orange Intermediate, red Advanced.
- Status colors stay system green, orange and red.

**App icon** ("F1 Flat Sleepy", commit `98e48ea`)
- A flat, cel-shaded honey drop with sleepy closed eyes, blush and a small
  smile, melting into a two-tone puddle.
- It sits on an espresso tile (`#4E3B2D`, cocoa `#2A211B` in dark mode)
  with faint honeycomb hexagons.
- Colors: base `#F5A014`, shadow `#DB8300`, highlight `#FFC247`, blush
  `#FF8A5C`, ink `#3B2A1E`.
- Layers: face, drop, puddle, comb. Compile with `tools/make_icon.sh` and
  review with `tools/icon_review.sh` (writes `/tmp/Kkul-icon.png`).

**Known quirk:** Grammar's filter menu and search field are system controls
and draw as lighter glass on the brown. Custom versions were offered, but the
owner hasn't asked for them.

## 8. History, in order

**M1 Core loop** (S-001–S-008)
- Import Yomichan zips.
- Find dictionary forms in text.
- See new words grouped by level.
- Connect to Anki and skip known words.
- Note type and decks.
- Add checked words; untick or edit a word.

**M2 Rich cards** (S-009–S-011)
- Audio, Pixabay picture, IPA pronunciation.

**M3 Control** (S-012–S-015)
- Change a word's level.
- Dictionary priority.
- Past sessions.
- Deck and tag names.

**M4 Speed** (S-016–S-018, S-022)
- Keyboard-only mining.
- Mine from any app.
- Subtitle stripping.
- OCR on pictures.

**M5 Polish** (S-019–S-021)
- First icon.
- First-run states.
- Settings window.

**Architecture check-in**
- Card making moved into KkulKit (`docs/architecture-review-2026-11-20.md`).

**M6 Grammar** (S-023–S-027)
- Grammar pages and marks.
- Grammar cards and detection in text.
- NIKL official list.

**Warm redesign** (2026-11-21)
1. Honey accent and design tokens.
2. System, Light or Dark appearance picker.
3. Honeycomb light and Cocoa dark surfaces.
4. Espresso sidebar on a cream page.
5. Warm toolbar on every page.
6. Honey Settings, with honey as the macOS accent.
7. Buttons that stand out.
8. Remove from Anki.
9. **Layout redesign:** toolbar tabs instead of a sidebar (`61f8cb6`); the
   clock button on Mine only (`5a6bf74`).
10. **Espresso frame** with cream sheets (`af1e9f6`); the inspector sheet kept
    full height (`c832867`).
11. **New icon** F1 (`98e48ea`).
12. **Stats tab** (2026-11-22, `7cd7e5c`–): a study log (`StudyEvent`), then the tab
    from style board option "A · Dashboard": headline cards with trends (2 × 2 when
    narrow), one honeycomb grid per category (Activity, Mined, Added to Anki, Grammar)
    cycled with arrows, dots, a two-finger swipe or ← →, Vocabulary, Grammar by official level, and soft
    hexagon milestone badges.
13. **Welcome tour** (2026-11-22): from an onboarding style board and the owner's feedback
    video. Layout A, pressable buttons, the drop guiding ten steps (Japanese before
    dictionaries; voice and Pixabay key in the media step). New settings it sets: level decks
    on or off, any parent deck with an optional folder, Japanese on cards. Opens by itself only on new installs; Help › Kkul Tour and What's New in Kkul.
14. **Signing:** `build.sh` signs Kkul with the first Apple Development certificate in the
    keychain (a free one works), so Keychain and privacy permissions survive rebuilds. The WWDR G3 intermediate
    had to be imported into the login keychain by hand.
15. **Hover lookup** (M9): hold Shift alone over Korean in any app for a honey-drop popup
    (style board picks C, underline, above). Uses Accessibility (text and keys) and Screen
    Recording (subtitles, optional). Off by default: Words › Turn On Hover Lookup (⌥⌘L).
16. **Kiwi engine** (S-037, step 1): Kiwi's official xcframework (v0.24.1) links into KkulKit
    from `Vendor/` (git-ignored; `tools/fetch-kiwi.sh` fetches it, `--model` adds the model for
    tests). `WordFinder(store:kiwi:)` reads sentences with Kiwi, confirms words in the
    dictionaries and falls back to the rules. Scores 51/55 vs 36/55 on tricky words.
17. **Word reader** (S-037 done): `KiwiReader` downloads Kiwi's model when picked (pinned,
    checksummed) into `Kiwi/` next to the database and loads it in the background; Mine and
    hover lookup use it. Tour step after Dictionaries and Settings › Dictionaries › Word reader.
    What's New edition 2 tells existing users about hover lookup and Kiwi.
18. **Menu bar** (S-038): a `MenuBarExtra` honey drop (template icon, face cut out) with a
    header switch, Open Kkul, Settings, Quit. With lookup on, closing the window keeps Kkul
    running without a Dock icon (`Background`, `AppModel.staysInMenuBar`). Open at login via
    SMAppService, off by default. Kiwi unloads after 10 idle minutes. Tour step "Look up words
    anywhere" explains both permissions.
19. **Word status** (S-039): `WordMark` rows (Known, Ignored, when first met, when added) and the
    `WordStates` cache (`AppModel.words`) give every word New, Seen, Learning, Known or
    Ignored; Learning comes from the Anki deck (`deckLemmas`) and Kkul's adds. Each text keeps
    its `TextReading` (every occurrence), scored by `Comprehension`. Mine underlines the text
    (folded or whole, ⌥⌘T) with a stage bar; rows get a chip; ⌘K Mark as Known, ⌘J Ignore;
    the hover popup has the chip and K/I keys. A word is New in the text where you first meet it.
20. **Fast tabs**: `PageStack` keeps every page built after its first visit (and builds them in
    the background after launch), so switching shows a page instead of rebuilding it (0.6–1.2 s
    before). Page toolbar buttons live in fixed slots in ContentView (`PageToolbarButton`), focus
    lives outside the big lists, and Stats reloads only when it shows.
21. **Three columns** (S-040): wide Mine shows the text (`ReadingColumn`, score card, linked
    words), the words (no sentence column) and the details; narrow folds the text to one line
    with a Full Text popover. The Sentence box jumps to the sentence.

## 9. What's next

**The redesign plan** (4 steps)
- [ ] **Step 1, palette and tokens.** Built. The owner may still polish it.
- [x] **Step 2, design pass.** Done 2026-11-21 (commits `b43aab3`–`5bc4031`).
  The owner picked from a style board: honey selected rows with ink text
  (`UI/HoneySelection.swift`), bold solid level badges (`Palette.level*`), and
  ink Anki status text in a background window. Also: ⇧⌘E Edit Text, shortcuts
  in tooltips, "Text" instead of "Session" in the UI, and relaunch restores the
  page, text, details panel and grammar point.
- [ ] **Step 3, delight.** Short reward animations through `Motion` (e.g.
  `Motion.celebrate`, a honey pop on Add to Anki, rolling counters) and
  friendly, warm empty states.
- [x] **Step 4, app icon.** Done.

**Grammar trail, next** (the owner chose a static trail first)
- Kkul's walk to the next checkpoint when a lesson is done.
- The stamp moment at the end of a region, then a stamp book page.
- Region outfits and accessories.

**Approved for later**
- **Stats tab:** built (M7). The owner decided: **no Anki statistics** in Kkul and
  **no daily goal**. The earlier "Sources" section idea (option "D3") wasn't built;
  ask before adding it. Possible extras they saw on the board but didn't pick: a
  "Your year" card and a range menu.
- **First-run welcome:** built as the welcome tour (M8). Still open from the ideas list: a
  guided first text with bubbles on the real controls, optional tour sounds, a word of the day.

**Small open items**
- Maybe skip the remove confirmation for words that were just added, but only
  if the owner asks.
- Custom filter and search controls on the brown toolbar, if they ask.

**Backlog "Later"** (docs/STORIES.md)
- Kiwi analyzer, if accuracy is poor.
- Better short translations with an on-device model.
- Several pictures to choose from.
- Paid natural TTS voices.

**Dropped** (don't build)
- Accounts and sync.
- Other target languages.
- Editing your existing Anki notes.
- AI or online translation.
