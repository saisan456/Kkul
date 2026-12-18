# Kkul design system

Kkul is a Mac app first: Apple's toolbar, controls, and type.
On top of that it is **warm, inviting, and a little playful**, because
learning Korean should feel like a treat, not a chore. Honey (꿀) is the
theme. Fun never costs speed: a reward plays while the next action is
already possible.

Views use tokens, never raw colors, radii, widths, or durations.

## Theme.swift: accent

- The brand is **Honey** (`Theme.honey`): light `#FFCB6B`, base `#F5A014`,
  deep `#9A5800`, the gold of the app icon. `ThemeStore.brand = .honey`,
  `defaultID = "system"`: honey shows while the Mac's accent is
  Multicolor. Any other Mac accent wins. People can also pick Honey in
  Settings > Appearance.
- Light or dark: `ThemeStore.mode` (System, Light, Dark; System is the
  default), picked in Settings > Appearance. It sets `NSApp.appearance`.
- macOS's own accent (list selection, Settings tabs, focus
  rings) is `AccentColor` in `Icon/Colors.xcassets`, declared as
  `NSAccentColorName` in `Info.plist.in`. It shows while the Mac's accent
  is Multicolor. Keep it the same as `Theme.honey.base`.
- Fills and tint: `.tint` or `Palette.accent`. Never a hex in a view.
- Accent-colored text: `Palette.accentText` (deep in light mode, light in dark).
- Text on an accent fill: `Palette.onAccent`. Honey is bright, so this is
  dark ink, never a fixed white.
- Level badges are solid fills with dark ink text, the same in both modes:
  `Palette.levelBeginner` green, `levelIntermediate` honey, `levelAdvanced`
  coral, text `Palette.ink`. Never a see-through wash.
- Semantic status colors (Anki connected, added, error) stay system green,
  orange, and red. They are not the accent.
- Selected list rows use `.honeySelection(isSelected:)` (`UI/HoneySelection.swift`):
  full honey with `Palette.onAccent` ink while the list has focus in the key window,
  the Hero tone otherwise. The system highlight (darker orange, white text) is off.
- Toolbar text whose glass turns light in a background window (the Anki status)
  switches to `Palette.ink`. In dark mode the glass stays dark, so it keeps `.primary`.

## Surfaces.swift: warm ground

With the Honey accent, Kkul has its own solid surfaces: a honey cream in
light mode and **Cocoa** in dark mode (red-leaning brown). The main window
is an **espresso frame** with each page on it as a cream sheet, like
paper on a wooden desk. Browns are always solid: a white or black film
over brown turns it olive. Surfaces are
picked by hand, never mixed from the accent: a yellow film over gray turns
olive in the dark. With any other accent, the page stays a plain system
surface and cards get a faint accent wash. Increase Contrast always gets
plain system surfaces.

| Token | Light / Dark (Honey) | Use for |
| --- | --- | --- |
| `.warmCanvas()` | `#F2E0BE` / `#1F1915` | sheets and Settings, and the main window when the frame is off (other accents, Increase Contrast). Hides list backgrounds so the canvas shows, and runs under the toolbar. |
| `.espressoFrame()` | `Surface.frame`: `#62493A` / `#3A2D24` | the main window's ground (ContentView): brown under the toolbar and around the pages. Makes the toolbar's items draw light. |
| `.pageSheet(edges)` | `Surface.canvas`, `Radius.lg` | each column of the main window, as a raised cream sheet inset 8 pt on the frame. Mine's details panel is its own column and sheet, not the system inspector (on macOS 26 that floats as Liquid Glass, and its rim draws a light line down the frame). |
| `Surface.frameTrack` | `#4E3B2D` / `#2A211B` | a control's track on the frame, like the page tabs |
| `.warmFormRows()` | `Surface.card` | rows of a grouped Form (Settings). Settings pages also use `.warmCanvas()`. |
| `Surface.card` | `#F9EED8` / `#332822` | a card or grouped block on the canvas |
| `Surface.hover` | `#EBD6AE` / `#3A2D24` | hover fill on a row or card |
| `Surface.hero` | `#F0CF8E` / `#43301C` | one hero element per page: an empty state, a welcome card, a tag |
| `Surface.hairline` | `#DCC59D` / `#43362C` | rules between groups |
| `Surface.heat(1…4)` | `#FFE3A6` `#FFCB6B` `#F5A014` `#B86A00` / `#5A3F14` `#8A5A10` `#D98C0E` `#FFC247` | days on the Stats grids, light day to big day; also its trend lines and bars. Solid in every mode, Increase Contrast too. Other accents: the accent at rising strength |
| `Surface.shadow` | `#4A2E12` / `#0A0604` | the color of every shadow (`Elevation`): warm brown on cream, never gray |
| `Surface.heatEmpty` | `#EBD6AE` / `#45362B` | a day with nothing on the Stats grids, and the track of a Stats bar |

- No white surfaces. Cards are only a step lighter than the page.
- Dark surfaces lean red-orange (cocoa), never yellow-gray.
- Never a fixed gray. Text is `.primary` / `.secondary`.

## Elevation.swift: cards and shadows

The shadcn card, in honey (owner's picks 2B and 3, 2026-12-17). Never a hand-picked `.shadow`.

- `.card()`: `Surface.card`, a 1 pt `Surface.hairline` edge, `Radius.md`, and a raised shadow.
  Every card on a page uses it (Stats tiles and cards, the Review deck list, Mine's score card,
  the tour's cards). `.card(radius:)` for other corners, `.card(elevation: .floating)` for one
  over a scene, `.card(elevation: nil)` for one that sits flat.
- `.elevation(_:)`, one short scale:

| Level | Use for |
| --- | --- |
| `raised` | buttons (`.honey`), cards |
| `floating` | a card over the trail's scene, popovers, the hover lookup, tooltips, tips |
| `overlay` | a panel over the page: the lesson |

- Honey glows (the page tabs' pill, `.honeyProminent`, the segment thumb) stay accent-colored:
  they are light, not height.
- The page sheet's shadow on the espresso frame is the frame's own and stays.

## HoneySegmented.swift: segmented controls

Owner's pick 1C, 2026-12-17: the page tabs' honey pill on a `Surface.hover` track, springing to
the new choice with `Motion.stretch`, `Palette.onAccent` text on the thumb. Use
`HoneySegmented` instead of `.pickerStyle(.segmented)` everywhere, Settings too (wrap it in
`LabeledContent` in a Form). Height `Layout.buttonHeight`: a `Layout.segmentHeight` thumb in a
3 pt track.

## Radius.swift: corners

Soft and friendly. Use `.rounded(Radius.x)` (continuous corners).

| Token | Value | Use for |
| --- | --- | --- |
| `xs` | 6 | chips, key caps, thumbnails in a row |
| `sm` | 8 | controls, images in the inspector |
| `row` | 10 | row hover and selection fills |
| `md` | 12 | cards, drop-target outlines |
| `lg` | 18 | hero cards (Get Started), the Settings preview |
| `xl` | 26 | floating glass panels |

Inner corners are concentric: inner = outer - inset. Capsules only for
tags and buttons, never for blocks.

## Layout.swift: widths

Columns: `listColumn` (260 to 360), `detailMin` (340), `detailsPanel` (280),
`grammarNameColumn`. Stats: `statsWide` (720, the content width for four cards in a row and
Vocabulary beside Grammar), `honeycombCell` (9, the largest grid cell), `milestoneBadge` (44). Other sizes: `readingWidth`, `settingsWidth`,
`dictionariesHeight`, `sessionsSheet`, `popoverWidth`, `dot`. Spacing is
`Space` in `Grid.swift`.

- `windowMin` is worked out from the columns (list min + detail min +
  chrome, 680 wide). A page whose columns need more than the window
  allows gets pushed off both edges, so a new column or a raised minimum
  updates this sum.
- Columns side by side in a page use an `HStack` with min/ideal/max frames,
  not `HSplitView`: a split view keeps its first pane wide and pushes the
  rest past the window's edge.
- No fixed `width:` on text columns inside rows. Use min and max so they shrink.
- The `*-narrow` snapshots show Grammar, Official, and Mine with the
  inspector at `windowMin`. Check that nothing is cut off at either edge.

## Window: tabs, not a sidebar

The main window has no sidebar. The toolbar holds, left to right: Anki
status, the page tabs (`PageTabs` in `UI/PageTabs.swift`: an icon and a
name per tab, the chosen one on a honey pill that glides with
`Motion.select`), then the page's own items. Mine's include the clock
(recent texts), since texts belong to mining.

- A new main page is a case in `PageTab` (and `Page`). Keep it to a few:
  Mine, Grammar and Stats. Anything you set up once goes in Settings
  (Dictionaries); anything you reach now and then gets a toolbar button
  with a popover (Sessions).
- A page with sub-lists switches them inside the page (a `HoneySegmented`
  switch, like the one in the corner of the trail's first scene), not with more tabs.
- The window shows no title; the tabs say where you are.

## Motion.swift: animation

Every animation goes through `Motion`. Under Reduce Motion each one
becomes a short fade, and `pulse` is nil (no loops).

| Token | Use for |
| --- | --- |
| `hover` | hover fills |
| `quick` | presses, ticking a word, small flips |
| `ui` | a section opening, a value changing |
| `select` | selection moving through a list |
| `appear` / `dismiss` | something arriving / leaving (leaving is faster) |
| `glide` | scrolling to a spot |
| `numberRoll` | counters, with `.contentTransition(.numericText())` |
| `listChange` | rows inserted or removed |
| `celebrate` | a reward: card sent to Anki, grammar point marked Known |
| `pulse` | a slow waiting loop (optional; nil under Reduce Motion) |

| `draw` | a check mark drawing itself |
| `drip` | a honey drop falling into the Add to Anki jar |
| `sweep` | the honey glow over the text after Find Words |
| `stretch` | the tab pill stretching toward the new tab |
| `slide` | the Stats grid sliding to the next category, and the tour's steps |
| `spin` / `breathe` | small loops (nil under Reduce Motion) |
| `reveal` / `revealTransition` | content arriving: a blur-fade, rising 8 pt (Animate UI's blur-fade) |
| `press`, `land`, `flip`, `fall(i)` | the tour: a chunky button pressing, the drop landing, the card turning, confetti |

### Reveal (owner's pick 4C, 2026-12-17)

`.reveal(index:key:after:onShow:enabled:)` (`UI/Reveal.swift`) fades content in from a soft
blur, rising 8 pt, rows `Beat.revealStagger` (40 ms) apart. Only the first `Beat.revealCap` (8)
rows wait their turn; rows past 16 don't animate at all.

- Plays the first time a view shows for its `key`, and when the key changes. A row rebuilt by
  scrolling stays put. `onShow: true` plays again when its page comes back (Stats, Review).
- Where: the Find Words rows behind the sweep (`after:`), Review's header and decks, the Stats
  cards, and the lesson panel (`Motion.revealTransition`).
- Never in the window's first second, in snapshots, or for search results and filtering.
  Under Reduce Motion it is a short fade. Only the look waits: keys work at once.

Keyframe timings (squish, pop, ripple, hop, react, stagger, linger) are in
`Motion.Beat`. Keyframes skip under Reduce Motion: pass a constant trigger.

### Delight moments (owner's picks, 2026-11-21, board 3)

- **Mascot**: `HoneyDrop` (`UI/HoneyDrop.swift`), the icon's sleepy drop
  with its puddle, in 7 moods and 3 reactions. Colors: `MascotPalette`,
  the same with every accent.
- **Add to Anki**: drops fall from each ticked word into the button, which
  becomes a `HoneyJar` filling with the real progress; then it pops full,
  checks land in a wave, and `AddedNote` shows the happy drop with the count
  rolling up (`Mine/AddReward.swift`). Remove from Anki stays quiet.
- **Find Words**: a honey sweep over the text line, new words marked with
  `Surface.mark`, then the list fades in. Keys work at once.
- **Tick**: `.honeyCheckbox` squishes and draws its check.
- **Grammar**: `GrammarMarkIcon` pops and ripples; `LessonProgress` closes
  its ring, glows, and shows the proud drop's "Lesson done" for a moment;
  `KnownCounter` rolls over a honey bar (`Grammar/GrammarRewards.swift`).
- **Anki status**: a spinning honey ring while checking, then the dot.
- **Tabs**: the pill stretches like honey and the new tab's icon hops.

Rules:
- Rewards are short (under half a second) and never block input.
- One celebration per action. Don't celebrate routine things (typing, scrolling).
- Search results and filtering don't animate. Speed wins.
- Units never animate, only the number.
- Never animate a view's first layout: nothing reveals in the window's first second.
- Hover never moves a selection. Only a click or a key does.

## Words and empty states

- Friendly and short. Empty pages use `MascotEmptyState` (`UI/MascotEmptyState.swift`):
  the honey drop in a mood, a friendly line, and the first action as a button
  with its shortcut (`ShortcutLabel`), or a `KeyHint` when the action is a key.
  Owner's pick "5C", 2026-11-21. Moods: sleepy (no text), proud (no new words),
  snoozing (no texts), awake (nothing selected), searching (no results),
  worried (Anki isn't open, in the Add footer with Open Anki and Retry ⌘R).
- Never `.fixedSize` on wrapping text in a view that can sit in the details
  panel: its height follows its width, and AppKit loops (and crashes) while
  the panel animates closed.
- Repeating animations go on the modifier (`.animation(Motion.breathe, value:)`),
  never in `withAnimation`: a repeating transaction leaks into whatever appears
  at the same time.
- Hangul is large and is the star of each row. Readings and English sit
  below or beside it in `.secondary`.

## Components.swift: buttons

The system's bordered style draws a see-through honey fill with honey
text, which disappears on the cream canvas. Kkul's buttons stay solid,
in front and background windows alike.

| Style | Looks like | Use for |
| --- | --- | --- |
| `.honey` | `Surface.card` pill, hairline border, soft shadow, `.primary` text | every ordinary button in a page. It is the default for pages (ContentView) and Settings, so a plain `Button` gets it. |
| `.honeyProminent` | solid `Palette.accent`, `Palette.onAccent` text, warm glow | the one primary action per page (Find Words, Add to Anki). Disabled: a tan `Surface.hover` pill with `.secondary` text, still visible. |

- Height `Layout.buttonHeight` (28). Hover lifts, a press darkens and
  scales to 0.97 with `Motion.quick`.
- Toolbar items keep the system's glass: put `.buttonStyle(.automatic)` on
  buttons inside `.toolbar`.
- `.plain` and `.borderless` stay for icon buttons and row links. Text
  links are `.plain` with `Palette.accentText`, never `.link`, which is
  always the system's blue.
- An action that can be taken back offers its undo in the same place:
  after Add to Anki the button becomes Remove from Anki. Removing deletes
  data in Anki, so it asks first (a destructive confirmation dialog).

## Controls

- System controls otherwise. Style with `ButtonStyle` / `ToggleStyle`,
  never rebuild a control from shapes.
- Liquid Glass only on floating controls, never on content.

## Stats page

One cream sheet that scrolls (`Stats/StatsPage.swift`), cards on `Surface.card` with
`Radius.md`: headline cards with trend lines, the daily grid, Vocabulary and Grammar,
Milestones.

- Grid cells and badges are flat-top hexagons with soft corners (`Hexagon` in
  `Stats/ActivityGrid.swift`), weeks as columns, every other column half a cell lower.
- Earned milestone badges use `MascotPalette` (the brand's honey, the same in both modes)
  with `Palette.ink` checks. A white shine sits only on honey, never on brown.
- Numbers use the rounded system font, `.monospacedDigit()`.

## Welcome tour

The tour (`Onboarding/`) fills the main window on one cream sheet, with the tabs hidden.

- The drop talks from `SpeechBubble`: `Surface.card` with a hairline and a tail toward it, text
  typing at `Motion.typeTick` (Return finishes it). Width `Layout.tourBubble`.
- Progress is `HoneyProgress`: a honey bar with a little drop riding its edge.
- Buttons are `.pressable` and `.pressableQuiet`: chunky, with an edge underneath in
  `Palette.accentEdge` (the accent's deep shade) that they press into. Only in the tour and
  What's New; the rest of Kkul keeps `.honey` and `.honeyProminent`.
- Answer cards use `ChoiceCardStyle`: picked ones get an accent ring, `Surface.hero` and the edge.
- `LivelyDrop` breathes, hops every few seconds, and bounces when its mood changes or the tour cheers.
- Sizes: `tourDrop` (64), `tourHeroDrop` (150), `tourContent` (640), `tourCard`, `tourJar`.
- Steps slide in with `Motion.slide`; the demo's sweep uses `Motion.tourSweep`.

## Word status (S-039)

`UI/WordStatusStyle.swift`. Status colors are data, the same with every accent, like the Stats grid
("Warm honey", owner's pick 2026-11-22): New deep orange `C2410C`/`FF8A5C`, Seen honey
`E08A00`/`FFB02E`, Learning pale honey `F5B640`/`FFD27A`, Known soft green `8FB86A`/`9CCB7A`
(light/dark). Use `WordKnowledge.color`, never the hex values.
- In text: a solid 2.5 pt bar under the word (`StatusUnderlines` text renderer with the
  `StatusUnderline` attribute), on New, Seen and Learning words. Known and Ignored stay plain.
  Text selection would draw the text itself and drop the bars, so this text isn't selectable.
- `StatusChip`: caption semibold in a capsule, the color at 22% with a 50% stroke, `Palette.ink`
  text in light and the color in dark; on a honey selected row it turns `onAccent`. Ignored is gray.
- `StageBar`: 120 × 8 capsule split into Known, Learning, Seen, New (most known first), then the
  percent understood and "N to learn". The whole text grows up to `Layout.wholeTextHeight`, then scrolls.

## Mine's three columns (S-040)

`Mine/ReadingText.swift`. Wide: `ReadingColumn` (`Layout.textColumn`, 340) beside the words and
the details, each its own page sheet. It folds to `TextPreview` on top when the words would get
narrower than `Layout.wordsColumnMin` (460). The text is 16 pt with `Space.sm` between lines, one
paragraph per line of the original. Words with a row are `kkul-word:` links; the selected word
gets `StatusUnderlines.selectedFill` (honey at 42%). `ScoreCard` sits on `Surface.card` with
`Radius.md`. The narrow Full Text link is honey text (`Palette.accentText`, semibold), and the
popover is `Layout.fullTextPopover`. The details' Sentence box is a whole-box link with a
1.5 pt honey edge on hover.

## Hover lookup

The popup (`HoverLookup/LookupPanels.swift`) is a borderless, non-activating panel over every app:
`Surface.card` bubble with a hairline and a tail toward the word (`BubbleShape`, bottom when the
popup sits above, top when it flips below), the drop (`Layout.lookupDrop`) in its corner, text
`Layout.lookupWidth` wide. The word gets a glowing `MascotPalette.body` underline in a click-through
panel. Level chips use the level colors with `Palette.ink`; "In Anki" uses `levelBeginner`.
