# Kkul — User stories

Snapshot pages: `grammar`, `grammar-detail`, `grammar-search`, `mine-empty`, `mine-results`, `mine-adding`, `dictionaries`, `dictionaries-importing`, `settings`, `sessions`.
Test fixtures: a small Yomichan zip cut from KRDICT (≈200 entries), CC100 frequency and IPA zips (same words), a fake AnkiConnect server for unit tests.

## M1 Core loop — paste text, get Anki notes

### S-001 Import a Yomichan dictionary zip
As the user, I click Import on the Dictionaries page, pick a `.zip`, and it shows up in the list with its title, kind, entry count and an on switch.
Screens: dictionaries, dictionaries-importing
Acceptance:
- [unit] `krdict_v2.zip` imports 142,789 entries (117 headwords not written in Hangul are skipped). Level comes from field 7 (초급/중급/고급), part of speech from field 2, senses from field 5 (the headword copy is dropped).
- [unit] `term_meta_bank` zips import as kind Frequency (`freq` rank) or Pronunciation (IPA).
- [unit] A zip with no `index.json`, a broken JSON file, or an unknown format is rejected with a readable error, and nothing is half-imported.
- [unit] Importing the same title and revision twice says "Already imported" instead of making a duplicate.
- [unit] A zip of zips imports every Korean dictionary inside; one with none (the user's Japanese "Yomichan Dictionaries.zip") says so and names what it holds.
- [self] Several imports started at once run one after another, never "database is locked".
- [unit] Each translation dictionary gets its language (English, Japanese) from its senses.
- [self] A progress bar shows during import, and the window stays responsive while importing the full KRDICT.
- [self] The list survives a restart.
UX:
- Flow: Dictionaries page "Import Dictionary…" button, File > Import Dictionary… (⌘⇧I), or drop a .zip on the page -> open panel (multi-select allowed) -> a row appears at once with a progress bar "Importing KRDICT — 61,200 of 142,906 words" and Cancel -> the row shows title, kind and word count, switched on. Cancel or Escape removes the partial import.
- Surface: sidebar page (a place people come back to), with the progress inline in the row, not a sheet.
- States: empty "Add the Yomichan dictionaries Kkul uses to look up words." with "Import Dictionary…" and "Open Yomichan Folder"; error inline in the row: "Unable to import ipa2.zip. It isn't a Yomichan dictionary." with Remove; "KRDICT is already imported."
- Words: kind labels "Translations", "Frequency", "Pronunciation". Row context menu: "Turn Off", "Show in Finder", "Remove Dictionary". Removing asks "Remove KRDICT?" with "Remove" and "Cancel".
- Access: Delete key removes the selected dictionary (with confirmation); VoiceOver reads "KRDICT, Translations, 142,906 words, on".
Status: done

### S-002 Find the dictionary form of words in pasted text
As the user, I paste Korean text and Kkul turns each word into its dictionary form and looks it up.
Screens: mine-results
Depends: S-001
Acceptance:
- [unit] 먹었어요 → 먹다, 갔는데 → 가다, 예뻐요 → 예쁘다, 학교에서 → 학교, 친구들이랑 → 친구, 공부했습니다 → 공부하다, 추워서 → 춥다, 몰라 → 모르다, 했어 → 하다, 나는 → 나, 날을 → 날, 아직도 → 아직, 받았거든요 → 받다.
- [unit] A truly ambiguous form lists the other readings: 들었어 → 들다, also 듣다.
- [unit] Hangul is normalized to NFC first. Non-Hangul text, timestamps and SRT numbering are ignored.
- [unit] Particles, endings and grammar entries (문법‧표현) are never returned as words.
- [unit] Each word keeps the first sentence it appeared in and its surface form.
- [unit] A 200-line song finishes in under one second on this Mac.
Status: done

### S-003 See the new words in a pasted text
As the user, I paste text on the Mine page and press Find Words (⌘↩) to get one row per unique word: Korean, level badge, short and full translation, and the source sentence with the word bolded.
Screens: mine-empty, mine-results
Depends: S-002
Acceptance:
- [snap] mine-empty shows a large text area with placeholder text and a disabled Find Words button.
- [snap] mine-results lists rows grouped Beginner / Intermediate / Advanced, each with a count.
- [unit] English dictionaries pick the words and the translation; KRDICT JP adds the Japanese equivalents (자세 → posture, しせい【姿勢】).
- [unit] Level comes from KRDICT first, then CC100 rank (≤3,000 Beginner, ≤10,000 Intermediate, else Advanced), then Advanced.
- [unit] The short translation is the first sense, cut at the first `;`, with parentheses removed and ≤30 characters at a word boundary.
- [self] Words not found in any dictionary show in a collapsed "Not in Dictionary" section and are never sent to Anki.
UX:
- Flow: Mine page -> text area has focus -> paste -> Find Words (⌘↩, or the toolbar button) -> results replace the empty state below a collapsed one-line text preview; click the preview to edit the text again -> Escape returns focus to the text.
- Surface: sidebar page with one list (a place people come back to). The word list is a table: tick, Word, Level, Short Translation, Sentence. Selecting a row shows full translation, form and pronunciation in an inspector (toggle with ⌥⌘I).
- States: empty "Paste Korean text — subtitles, lyrics, anything — to find words you don't know yet." with Find Words disabled until text exists; loading over 0.5 s "Finding words…"; no words "No new words in this text." with the "Already in Anki" count; Hangul-free text "This text has no Korean in it."
- Too much: long sentences truncate in the middle with the full sentence in a tooltip; 2,000 rows scroll smoothly.
- Words: group headers "Beginner · 14", "Intermediate · 9", "Advanced · 3"; "Not in Dictionary · 4" collapsed at the bottom.
- Access: level badges show the word and a color, never color alone; VoiceOver row "먹다, eat, Beginner, new, ticked".
Status: done

### S-004 Connect to Anki
As the user, I see in the toolbar and in Settings whether Kkul can reach Anki.
Screens: settings, mine-results
Acceptance:
- [unit] Kkul calls AnkiConnect `version` at `http://127.0.0.1:8765` (address editable) and accepts version 6 or later.
- [snap] Settings shows Connected (green), Anki not running, or AnkiConnect missing, each with one line on how to fix it.
- [self] Kkul checks again when the app becomes active and when Retry is pressed.
UX:
- Flow: automatic on launch and when the app becomes active -> status in the toolbar -> click it for a popover with the fix and Retry.
- Surface: toolbar status item with a popover (a few related choices tied to one control); the address field lives in Settings > Anki.
- States: "Connected to Anki" (green dot + text); "Anki Isn't Open" with "Open Anki"; "AnkiConnect Isn't Installed" with "In Anki choose Tools > Add-ons > Get Add-ons and enter 2055492159." and "Copy Code".
- Words: tooltip "Shows whether Kkul can reach Anki. Click for details."
- Access: status is text plus color; the popover's first button has focus.
Status: done

### S-005 Skip words I already have
As the user, words that already exist anywhere in my `Korean` deck are hidden from the new-word list.
Screens: mine-results
Depends: S-003, S-004
Acceptance:
- [unit] One `findNotes` for `deck:"Korean"` (with subdecks), then `notesInfo` in batches of 500. A word is known when it is written in a note's first field, or in any field named like Korean, Word, Vocab, Front, Expression, Hangul. Escapes `"`, `*`, `_` and `:`.
- [unit] Matching ignores HTML in fields: `<b>먹다</b>` counts as known.
- [snap] An "Already in Anki · 12" line can be expanded to show the hidden words.
- [self] Without Anki, rows show "Not checked", and Add to Anki is disabled with the reason shown.
UX:
- Flow: runs as part of Find Words, no separate step -> "Already in Anki · 12" row at the bottom of the list -> click to expand the hidden words (read-only, greyed).
- Surface: inline, collapsed list section (information that needs no action).
- States: without Anki every row shows "Not checked" and the toolbar says "Anki Isn't Open"; Add to Anki is disabled with the tooltip "Open Anki to check for words you already have."
- Words: "Already in Anki" only, never "duplicate".
- Access: VoiceOver "Already in Anki, 12 words, collapsed".
Status: done

### S-006 Set up the Kkul note type and decks
As the user, the first time I add words, Kkul creates the `Kkul Korean` note type and the three level decks without touching anything else.
Depends: S-004
Acceptance:
- [unit] `createModel` with fields Korean, Audio, Translation, Japanese, ShortTranslation, Sentence, Picture, Pronunciation, Level. Card 1 is Korean → English, card 2 is the Reverse Card (Short Translation → Korean, with the picture as a hint), with clean CSS that supports dark mode.
- [unit] `createDeck` for `Korean::Kkul::1 Beginner`, `2 Intermediate` and `3 Advanced`, only if missing.
- [unit] If `Kkul Korean` already exists with different fields, Kkul adds the missing fields and never deletes any.
- [manual] Both cards look clean in Anki desktop and AnkiMobile, in light and dark mode.
Status: done

### S-007 Add the checked words to Anki
As the user, I press Add to Anki and every checked word becomes one note in its level deck.
Screens: mine-results, mine-adding
Depends: S-005, S-006
Acceptance:
- [unit] `multi` batches of 10 `addNote` calls (so Cancel can stop between batches). Each note is in its level deck with tags `kkul` and `kkul::beginner`/`intermediate`/`advanced`. `allowDuplicate` is false.
- [unit] If one note fails, the others still go in, and the failed row shows the error.
- [snap] mine-adding shows progress. Added rows get a check mark and the note ID is saved.
- [self] Running the same text again finds 0 new words.
UX:
- Flow: Add to Anki button at the bottom right of the list, toolbar, or ⌘⇧↩ -> button title counts: "Add 26 Words to Anki" -> progress bar replaces the button "Adding 12 of 26…" (Cancel stops after the current note) -> each row gets a check mark as it lands -> summary line "Added 26 words to Korean::Kkul." with "Show in Anki" (opens the Browse window on tag kkul).
- Surface: inline in the page footer (one action on what is already on screen); no sheet.
- States: partial failure "Added 24 words. 2 couldn't be added." with the reason in each failed row and "Try Again"; nothing ticked: button disabled, "Tick the words you want to add."
- Words: "Add 26 Words to Anki", "Show in Anki", "Try Again".
- Access: ⌘⇧↩ works from anywhere on the page; VoiceOver announces the summary when done.
Status: done

### S-008 Untick or edit a word before adding
As the user, I untick a wrong word or edit its short translation inline before adding.
Screens: mine-results
Depends: S-003
Acceptance:
- [self] Space toggles the selected row. "Select all" and "Select none" work per level group.
- [self] Double-clicking the short translation edits it in place, and Return saves it.
- [unit] Unticked words are saved as Skipped and stay unticked in later sessions until ticked again.
UX:
- Flow: click the tick or press Space on the selected row -> double-click the Short Translation cell or press Return -> edit inline -> Return saves, Escape cancels. Group header context menu: "Tick All in Beginner", "Untick All in Beginner".
- Surface: inline in the row (changes one value on screen).
- States: an edited short translation shows a small pencil mark with the tooltip "Edited. The dictionary had: …"; empty short translation is not allowed: "The reverse card needs a short translation."
- Words: "Tick", "Untick", "Edit Short Translation" in the row context menu.
- Access: Space toggles, Return edits; VoiceOver "ticked" or "not ticked, skipped".
Status: done

## M2 Rich cards — audio, picture, pronunciation

### S-009 Korean audio on the front
As the user, every new note has an audio clip of the word read by the macOS Korean voice.
Depends: S-007
Acceptance:
- [unit] macOS `say` with the chosen Korean voice (Yuna by default) writes an AAC `.m4a` file. It's sent with `storeMediaFile` as `kkul_<hash of word and voice>.m4a`, and the Audio field holds `[sound:…]`.
- [snap] Settings > Cards turns audio on or off, picks the voice, plays a sample, and links to System Settings for more voices.
- [self] A play button on each row plays the same audio.
- [self] If no Korean voice is installed, Kkul shows how to add one in System Settings and still adds the note without audio.
Status: done

### S-010 Automatic picture on the back
As the user, every new note gets the top Pixabay picture for the word's English short translation.
Screens: mine-results, settings
Depends: S-007
Acceptance:
- [unit] Pixabay search uses `q=<short translation>` (without "to", "be", "a"; none for grammar descriptions), `safesearch=true`, and the first hit's `webformatURL`. Four searches run at a time. It's sent with `storeMediaFile` by URL and the Picture field holds `<img>`.
- [snap] Each row shows a small thumbnail with an × to remove it before adding.
- [self] With no API key or no internet, notes are added without pictures and one banner explains why.
- [snap] Settings has a Pixabay key field (stored in the Keychain) and a link to get a key.
Status: done

### S-011 Pronunciation on the back
As the user, the back of the card shows the pronunciation (발음, written in Hangul like 먹따) when the pronunciation dictionary has the word.
Depends: S-001, S-007
Acceptance:
- [unit] The Pronunciation field is filled from `ipa.zip`, and stays empty with no error when the word is missing.
Status: done

## M3 Control

### S-012 Change a word's level before adding
As the user, I click the level badge in the details panel (or use Level in the row menu) and choose another level, so the note goes into that deck.
Screens: mine-results
Acceptance:
- [self] The badge menu lists Beginner, Intermediate and Advanced. The row moves to the new group, and the card goes into that deck.
Status: done

### S-013 Choose dictionary priority
As the user, I drag dictionaries to set which one gives translations first, and turn dictionaries on or off.
Screens: dictionaries
Acceptance:
- [unit] Lookups follow the order and skip turned-off dictionaries. `krdict-kr-jp` can be turned off.
- [self] A turned-off dictionary is greyed out and its words disappear from new results.
Status: done

### S-014 Revisit past sessions
As the user, I open Sessions in the sidebar to see past pastes with their date, word counts and how many were added.
Screens: sessions
Acceptance:
- [snap] A list with the first line of each text. Opening one shows its results again with their status.
- [self] Deleting a session never touches Anki.
Status: done

### S-015 Change deck and tag names
As the user, I change the parent deck (`Korean`), the folder (`Kkul`) and the level deck names in Settings.
Screens: settings
Acceptance:
- [unit] The duplicate search and new notes use the new names. Existing notes are not moved.
Status: done

## M4 Speed

### S-016 Keyboard-only mining
As the user, I paste, press ⌘↩ to find words, move with ↑↓, toggle with Space, and press ⌘⇧↩ to add to Anki.
Acceptance:
- [self] Every command is in the menu bar with its shortcut.
Status: done

### S-017 Mine selected text from any app
As the user, I select Korean text in any app and choose Services → Mine in Kkul.
Acceptance:
- [manual] Kkul comes to the front with the text pasted and results already showing.
Status: done

### S-018 Strip subtitle files on paste
As the user, I paste a raw `.srt`/`.vtt` file's text or drop the file on the window, and only the spoken lines are used.
Acceptance:
- [unit] Cue numbers, timestamps, `<i>` tags and `[음악]`-style notes are removed.
Status: done

### S-022 Find words in a picture
As the user, I drop, paste (⌘V), or choose an image (a drama screenshot, a webtoon panel, a photo of a sign) on the Mine page, and Kkul reads the Korean in it and finds the words, like pasted text.
Screens: mine-empty, mine-results
Depends: S-003
Acceptance:
- [unit] Apple's Vision text recognition (`RecognizeTextRequest`, language ko-KR, accurate) runs on the device, with no internet.
- [unit] Lines come back in reading order, and each recognized line becomes a sentence, so the card's sentence is the line from the picture.
- [self] A test image with known Korean text finds the expected words.
- [snap] The editor shows the recognized text before Find Words, so mistakes can be fixed by hand. A small thumbnail of the picture stays above it.
- [self] An image with no Korean says "No Korean text found in this picture."
- [manual] ⇧⌘5 screenshot → ⌘V into Kkul works in one step.
Status: done

## M5 Polish

### S-019 App icon
A honey drop over a honeycomb cell on amber, in Liquid Glass (icons carry no letters, so no ㄲ). All appearances check out with `ictool`.
Status: done

### S-020 Empty and first-run states
As the user, the first launch walks me through: import dictionaries (with a button that opens my Yomichan folder), connect Anki, then the Mine page.
Screens: mine-empty, dictionaries
Acceptance:
- [snap] Each empty page explains itself in one sentence with one button.
Status: done

### S-021 Settings window
⌘, opens a Settings window with Anki (connection and decks), Cards (audio and pictures) and Appearance tabs. Values come from S-004, S-009, S-010 and S-015.
Status: done

## M6 Grammar

Source: NIKL's official grammar list (S-027), with explanations written fresh for Kkul from standard Korean grammar.

### S-023 Read every grammar point in order
As the user, I open Grammar and see every grammar point grouped by lesson. Selecting one shows its full page.
Screens: grammar, grammar-detail
Acceptance:
- [unit] The catalog loads with no errors, ids are unique, and points are in lesson order.
- [unit] Every point has a title, a pattern, a meaning, and at least one example with an English translation.
- [snap] The page is a list grouped by lesson next to the selected point's page: pattern in large type, meaning, Japanese equivalent, how to attach it (after a consonant, a vowel, ㄹ, ㅂ), notes (casual or formal, which persons it works with, which form is more common), examples, and related points.
- [self] Search (⌘F) filters by title, pattern, Korean and English ("수 있", "can", "because").
UX:
- Flow: Grammar -> list with the first point selected -> ↑↓ moves, the page follows -> related points are links that select them.
- Surface: a page with a list and a detail pane (a place people come back to).
- Words: section headers "Level 1 · Expressions"; the pattern line reads "Verb stem + (으)ㄹ 수 있다".
Status: done

### S-024 Mark grammar as learning or known
As the user, I mark a point New, Learning or Known, and see how far along I am per lesson and overall.
Depends: S-023
Acceptance:
- [self] The mark survives a restart (SwiftData `GrammarMark`, keyed by the point id).
- [snap] Each row shows its mark; the list header shows "59 of 336 known".
- [self] A filter shows All, New, Learning, or Known. Right-click a lesson header to mark or add the whole lesson.
- Keys: ⌘1 New, ⌘2 Learning, ⌘3 Known, also in a Grammar menu.
Status: done

### S-025 Send grammar points to Anki
As the user, I press Add to Anki on a grammar point (or a whole lesson from its header's menu) and get a grammar card in a Grammar deck.
Depends: S-023
Acceptance:
- [unit] A "Kkul Grammar" note type: front shows the pattern and title; back shows meaning, Japanese, how to attach, notes and examples.
- [self] Notes go to "Korean::Kkul::Grammar" (changeable in Settings > Anki), tagged `kkul kkul::grammar kkul::nikl-level-1`.
- [self] A point already in Anki shows "In Anki" and isn't added twice.
Status: done

### S-026 See the grammar in a mined text
As the user, after Find Words, a "Grammar" list shows each grammar point the text uses, with the sentence it appears in. Clicking one opens it on the Grammar page.
Depends: S-023, S-003
Acceptance:
- [unit] Detectors match on decomposed Hangul, so 갈 수 있어요 and 먹을 수 없어요 both find "Can and can't".
- [unit] Every example sentence of a point with detectors is found by that point.
- [unit] Common false friends don't match: 만나요 is not the particle 만, 수영 is not 수 있다.
- [snap] mine-results shows the grammar list with the points in list order, marked Known ones dimmed.
Status: done

### S-027 The official grammar list from NIKL
As the user, Grammar has the official list (NIKL): all 336 items of the National Institute of Korean Language's list (국제 통용 한국어 표준 교육과정, 2017, grammar levels revised 2020-11-17), from level 1 to 6, each with a full page.
Screens: grammarOfficial, official-detail, official-shared
Depends: S-023
Acceptance:
- [unit] The list is generated from NIKL's spreadsheet (`tools/nikl/gen-official-list.py`, source `tools/nikl/grammar-levels.tsv`): 336 items, 45/45/67/67/56/56 per level, NIKL's numbers, categories, related forms and meaning tags.
- [unit] Every item has a meaning and examples; lessons are "Level 1 · Particles", "Level 1 · Expressions", … in level, then category, then NIKL order.
- [unit] Every item has its own full text: meaning, forms and examples.
- [unit] Every example of an item with detectors is found by it.
- [snap] Each page shows the level, NIKL number and category, the official form and its related forms.
- [self] Mine's "Grammar in This Text" lists the official items the text uses, labeled by level.
Status: done

## M7 Stats

A personal stats page from Kkul's own study log. Owner's picks (2026-11-22): layout "A · Dashboard" from the style board, honeycomb cells in honey, one grid per category that you cycle through, no Anki statistics and no daily goal.

### S-028 See my headline numbers on a Stats tab
As the user, I open Stats (third tab, ⇧⌘S) and see words in Anki, my activity streak, grammar known and texts mined, each with a 12-week trend line.
Screens: stats, stats-narrow
Depends: S-033
Acceptance:
- [snap] Four cards in a row on a wide page; 2 × 2 with bigger numbers below `Layout.statsWide`.
- [unit] Streaks count local days; a today without activity yet doesn't break yesterday's streak; daylight-saving days count once.
- [snap] With nothing logged, the honey drop says stats start with the first text and offers Paste a Text (stats-empty).
Status: done

### S-029 See every day of the last year as a honeycomb
As the user, I see a year of days as hexagons, one grid each for Activity, Mined, Added to Anki and Grammar, and switch grids with arrows, dots, a two-finger swipe, ← → or VoiceOver.
Screens: stats, stats-mined, stats-added, stats-grammar
Depends: S-033
Acceptance:
- [unit] The grid starts on the calendar's first weekday 52 weeks back and ends today; shades follow fixed thresholds (Added 1–5, 6–15, 16–30, 31+).
- [snap] Month and weekday labels, today outlined, streak under the grid, a Less–More key.
- Hovering a day shows the date and what was done. The new grid slides in from the side you moved toward (a fade with Reduce Motion).
Status: done

### S-030 See how much everyday Korean I've added
As the user, I see the share of the 1,000, 5,000 and 10,000 most common words I've added, my words by level, and the word I met most this month.
Screens: stats-bottom
Depends: S-033
Acceptance:
- [unit] Coverage counts distinct words with a frequency rank, added through Kkul.
Status: done

### S-031 See my progress through the official grammar levels
As the user, I see Known and Learning for each of NIKL's six levels and an Up next point that opens on the Grammar page.
Screens: stats-bottom
Depends: S-027
Acceptance:
- [unit] Totals are 45/45/67/67/56/56.
- [unit] Up next is the first Learning point in list order, else the first New one.
Status: done

### S-032 Earn milestones
As the user, I earn badges for 100 to 10,000 words, 7-, 30- and 100-day streaks, and each finished official level.
Screens: stats-bottom, stats-narrow-bottom
Acceptance:
- [unit] Each badge is earned exactly at its threshold; the card says how many words to the next one.
Status: done

### S-033 Kkul keeps a study log
As the user, what I mine, add and learn is remembered by day, even after I delete a text.
Acceptance:
- [self] Find Words, Add to Anki and marking grammar Learning or Known log an entry; Remove from Anki and going back to New (the same day) take it back.
- [self] Deleting a text keeps its history.
- [self] An empty log is rebuilt once from the store: words dated by their Anki note id, texts by when they were mined, marks by when they last changed.
Status: done

## M8 Welcome

A short tour led by the honey drop, for new installs and from Help › Kkul Tour. Owner's picks (2026-11-22, from the onboarding style board and a feedback video): layout "A · Guide in the corner", cream speech bubble, honey progress bar, pressable buttons, drop-in welcome, slide between steps.

### S-034 Take a warm welcome tour
As a new user, the drop welcomes me, shows what Kkul does and its three places, then sets up Japanese, dictionaries, pictures and audio, Anki and where cards go, and ends with a celebration.
Screens: tour-welcome, tour-demo, tour-places, tour-japanese, tour-dictionaries, tour-dictionaries-choose, tour-media, tour-anki, tour-decks, tour-done, tour-narrow
Acceptance:
- [self] Opens by itself only on a new install (no dictionaries, no texts, never seen); Help › Kkul Tour opens it any time.
- [self] Steps in order: welcome, demo, places, Japanese, dictionaries, reader, media, Anki, decks, done. "I've used Kkul before" jumps to Japanese; Skip tour goes to the end; finishing returns to Mine and is remembered.
- [self] Answering No to Japanese turns the Japanese line off; Yes asks for a Korean–Japanese dictionary at the next step (skippable).
- [snap] Dictionaries: found in the Yomichan folder → Import all or Choose dictionaries…; none → a drop zone and what each kind adds; imports run in the background.
- [snap] Anki: a checklist that ticks itself (installed, open, AnkiConnect with Copy Code, connected), checking every two seconds.
- [self] Decks: any deck from Anki or a new one, Kkul's folder (may be empty), and level decks on or off.
- Return continues (or finishes the typing), Esc goes back. Reduce Motion: fades, no typing.
Status: done

### S-035 See what's new, and one-time tips
As the user, after an update the drop shows what changed, once; the first time I open Grammar or Stats, it gives one tip.
Screens: whats-new, stats-tip
Acceptance:
- What's New shows once per edition for people who already use Kkul (Help › What's New in Kkul shows it again); the tour counts as seen.
- Each tip shows once and goes away with Got It.
Status: done

## M9 Hover lookup

### S-036 Look up Korean anywhere by holding Shift
As the user, I hold Shift on its own and point at a Korean word in any app; the honey drop pops up over it with the dictionary form, pronunciation, level, meanings and Japanese, and I can add it to Anki without leaving the app.
Screens: lookup-popup, settings-lookup
Owner's picks (2026-11-22, hover style board): "C · Honey drop" popup, honey underline, above the word.
Acceptance:
- [unit] The eojeol under the pointer is found by UTF-16 offset (accessibility counts UTF-16); the sentence around it is kept for the card.
- [unit] A recognized line maps a point to its character, and a range to its box (video subtitles via text recognition).
- [self] Lookup reads a conjugated word as its dictionary form with the same rules as Mine.
- [self] A, or Add to Anki, sends the word with sentence, picture and audio to the usual decks, keeps it in a "looked up" text for the day, and counts it in Stats.
- Shift alone only: any other key while Shift is down turns lookup off until it's let go; a 0.1 s wait ignores quick taps.
- Keys while the popup shows: A add, P hear, ← → other matches, M mine the line, ⌘C copy, Esc close; any other key closes it and goes to the app.
- Settings › Lookup: on or off, reading subtitles and pictures, Accessibility and Screen Recording status with Allow buttons. Words › Turn On Hover Lookup (⌥⌘L).
Status: done (needs the owner's Accessibility permission to try for real)

### S-037 Pick Kiwi as a smarter word reader
As the user, I can pick Kiwi instead of the built-in rules (in the welcome tour and Settings); it reads whole sentences, so ambiguous forms, irregular verbs and missing spaces come out right.
Acceptance:
- [unit] Kiwi (official Kiwi.xcframework v0.24.1, fetched by tools/fetch-kiwi.sh, pinned and checksummed) loads its model and reads sentences.
- [unit] Kiwi's readings are confirmed in the dictionaries; anything unconfirmed falls back to the rules, and the rules' reading becomes another match when they differ.
- [unit] On 55 tricky words in real sentences with the real dictionaries: rules 36, Kiwi 51 (KiwiComparisonTests).
- [self] Picking Kiwi downloads the pinned model once (about 90 MB, SHA-256 checked, unpacked to about 104 MB next to the database), loads it in the background, and Mine and hover lookup read with it; until then, and when turned off, Standard reads. APP_TEST_KIWI_DOWNLOAD=1 runs the real download.
- [snap] Tour step after Dictionaries (owner's picks: "A · Two cards and an example", the irregular verb 들으면, download under the choice): Standard (Built in) and Kiwi (Recommended for subtitles and chats), the 들으면 → 듣다 example, progress, ready or Try Again. Skip keeps Standard.
- [snap] Settings › Dictionaries › Word reader: Standard or Kiwi, the model's size, Remove.
Screens: tour-reader, tour-reader-kiwi, settings-dictionaries
Status: done

### S-038 Keep Kkul in the menu bar
As the user, with Hover Lookup on, closing Kkul's window keeps it running as a honey drop in the menu bar, with no Dock icon, so lookup always works; it can open at login.
Owner's picks (2026-11-22): "C · The mascot's face" icon, "C · Header with the drop" menu, tour step "A · One step".
Acceptance:
- [self] Closing the window keeps Kkul running only while Hover Lookup is on (and "Keep Kkul in the menu bar" is on, the default); otherwise it quits as before.
- With the window closed Kkul leaves the Dock; Open Kkul (or M in a lookup) brings the window and the Dock icon back; ⌘Q quits; turning lookup off with the window closed quits.
- [snap] The menu: a header with the drop, "Hold Shift over Korean" and a switch, then Open Kkul, Settings…, Quit Kkul. The icon (template): the drop with its face cut out, happy when on, sleepy and dimmed when off.
- [self] Open at login is off by default (SMAppService); started at login with lookup on, Kkul starts in the menu bar.
- [self] Kiwi idles out of memory after 10 minutes without use and loads again on the next lookup.
- [snap] Tour step "Look up words anywhere" after Anki: Hover Lookup with why Kkul asks for Accessibility, subtitles and pictures with why it asks for Screen Recording, then Keep Kkul in the menu bar and Open at login. Settings › Lookup › Background has the same two.
Screens: tour-lookup, menubar-panel, settings-lookup
Status: done

## M10 Word status

### S-039 See how well you know every word
As the user, every word in my texts shows how well I know it (New, Seen, Learning, Known, or Ignored), and each text gets a score, so I can see what to learn next and pick texts at my level.
Inspired by Kimchi Reader. Owner's picks (2026-11-22, style board): "Warm honey" colors, "Underline" marks, everything but Known underlined, a "Chip" on rows, and a bar split into every stage (the owner's idea) for the score.
Acceptance:
- [unit] Precedence: Ignored > Known > Learning (in the Anki deck or added by Kkul) > Seen (met in an earlier text or a lookup) > New. The score counts running words; Known and Learning count as understood; Ignored is left out of both sides; rounded down; the stage shares add up to 100.
- [self] Find Words marks the words Seen; in the text where you first meet a word it shows as New. Unticking marks a word Ignored, ticking takes it back; Add to Anki makes it Learning, Remove from Anki takes it back to Seen.
- [self] Mark as Known (⌘K) unticks the word without ignoring it, and Known words start unticked in later texts; Ignore (⌘J) unticks and ignores. Both toggle.
- [self] Old texts get their reading when they open; the one-time backfill (seen, added, skipped) never runs again.
- [snap] Mine's text: the first line, or the whole text (⌥⌘T), with every word that isn't Known underlined in its status color; beside it the stage bar, the percent understood, and how many words are left to learn. Rows show a status chip.
- [snap] The hover popup shows the status chip; K marks Known, I ignores (press again to take it back). Settings › Lookup lists the keys.
Screens: mine, mine-whole-text, lookup-popup
Status: done

### S-040 Read the text beside the words
As the user, a wide Mine page shows three columns: the text I pasted, the words, and the details, so I can read and mine side by side.
Owner's picks (2026-11-22, three-column board): "Reading size", "Honey highlight", "Score card", "The whole box", "Opens over the list", "Text link".
Acceptance:
- [snap] Wide: the text column (reading size, underlined by status) with Edit Text, New Text and the score card on top (percent understood, words to learn, a bar of every stage and each stage's share); the words; the details. Rows have no sentence column.
- [self] Clicking a word in the text selects its row; selecting a row puts a honey highlight on the word in the text and scrolls to it.
- [self] The Sentence box in the details is a link: "Show in Text" scrolls to the sentence and flashes it, opening the full text when it's folded.
- [snap] Narrow (the words would get narrower than 460 pt): the text folds to its first line on top, with a "Full Text ⌄" link right beside it that opens the whole text over the list (⌥⌘T too). The score shrinks to fit.
Screens: mine, mine-selected, mine-narrow, mine-full-text, mine-inspector-narrow
Status: done

## M11 Review

Study Anki cards inside Kkul. Owner's decisions (2026-11-23): Anki stays the only scheduler. Kkul never keeps its own due dates and never edits notes. "Kkul words" studies Kkul's own deck in Anki.

How (spike on a throwaway Anki profile, 2026-11-23, AnkiConnect's JSON-RPC API at `POST /api/v1`):
- `application.navigate {view: deckOverview, deck}` selects the deck. Anki's own window moves to that deck's overview but does not come to the front.
- `scheduling.getQueue` gives cards in Anki's own order, with its limits and learning steps, plus new, learning and review counts. `decks.getCounts` gives the counts per deck for the deck list.
- `cards.render` gives question and answer HTML with the note type's CSS inlined. Sounds come back as `[anki:play:q:0]` placeholders, so Kkul plays the files from the note's `[sound:…]` fields, fetched with `media.get`.
- `scheduling.predict` gives the four button labels ("<1m", "10m", "4d"; strip the U+2068/U+2069 isolate marks) and a state token. `scheduling.answer {cardId, rating, stateToken, elapsedMs}` records the answer in Anki's review log, the same as answering in Anki.
- Kkul's own adds keep using the legacy endpoint. If `/api/v1` is missing, Review shows a one-line fix: update AnkiConnect.

### S-041 Review my Anki decks in Kkul
As the user, I pick a deck in a Review tab and study its due cards in Kkul, with Anki's own scheduling, so I don't switch apps between mining and studying.
Acceptance:
- [snap] A Review tab in the toolbar (⇧⌘R) shows my decks with New, Learning and Review counts, a "Kkul words" entry on top, and Study as the primary action. Empty state when nothing is due.
- [self] Study takes cards in Anki's order. Space shows the answer; 1–4 or the buttons answer Again, Hard, Good, Easy, each with its next interval. The counts update after every answer.
- [self] Answers land in Anki: the card's due date and review log match answering it in Anki itself.
- [self] Audio on the card plays on show (R replays it). Pictures and the note type's styling show.
- [self] ⌘Z undoes the last answer.
- [snap] Anki closed, or AnkiConnect too old: the review area shows the toolbar's one-line fix instead of cards.
- [self] Every answer is a `StudyEvent`, so review days count in Stats. No Anki statistics are shown.
Screens: review, review-question, review-answer, review-done, review-no-anki, review-narrow, review-decks-narrow
Status: done. Style picks: A4 (today's Kkul words header over the Anki-style deck list), B2 (card plus word-details side card), C3 (keycap answer buttons). Space, 1–4, R and Esc are read by the study screen itself (plain keys never reach the menu bar; the Review menu lists them), Space and Return answer Good once flipped, as in Anki; ⌘Z is Edit > Undo Answer. Not yet checked against a real Anki with the new client.

### S-043 Fold deck folders and sync from Kkul
As the user with about 100 subdecks, I fold the deck list's folders and sync with AnkiWeb from Kkul, so the list stays tidy and my phone matches without opening Anki.
Acceptance:
- [self] Every deck with subdecks has a disclosure triangle; closed folders hide what's inside. Option-click, Expand All and Collapse All open or close every level. ← and → close and open the selected folder. Open folders are remembered; at first only the folders above Kkul's deck are open.
- [self] Sync (bottom right of the deck list, Review > Sync with AnkiWeb ⌥⌘Y, and the Anki status popover) runs Anki's own sync (`collection.sync`), then reloads the counts. When Anki asks which side wins a full sync, Kkul says to choose in Anki's window. Anki closed or not signed in: the line under the deck list says why.
Screens: review, review-collapsed, review-synced
Status: done. Not yet tried against a real AnkiWeb account.

### S-042 Review just the words I mined
As the user, I study only the cards Kkul made, in Anki's order.
Acceptance:
- [self] "Kkul words" studies Kkul's own deck (`AnkiLink.kkulDeck`, `Korean::Kkul` by default, with its level and grammar subdecks), so Anki's limits and order still apply and nothing moves in Anki.
- [snap] When Kkul's folder is empty in Settings, so its cards share the parent deck with other cards, the entry says so and studies the parent deck.
- [self] A word's status in Mine follows its card: Learning while it's young, Known once its interval passes 21 days.
Status: in progress. The first two criteria are done with S-041; the word status in Mine is still open.

### Later
- A guided first text after the tour: small bubbles from the drop on the real controls (tick, level, Add to Anki).
- Optional soft sounds in the tour (off by default), a Korean word of the day on the last screen, and picking the look in the tour.

## Dropped
- Accounts, sync servers, sharing: one user on one Mac. Anki already syncs the cards.
- Japanese and other target languages: KRDICT JP is imported but never used for cards in version one.
- Editing or deleting existing Anki notes: Kkul only adds.
- AI or online translation: translations come only from the user's dictionaries, so it works offline.

## Later
- Kiwi morphological analyzer instead of rules, if S-002's accuracy isn't good enough.
- Better short translations with an on-device language model.
- Several pictures to choose from per word.
- Natural Korean voices from a paid TTS service.
