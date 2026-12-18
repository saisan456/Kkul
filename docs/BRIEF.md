# Kkul

A Mac app for one Korean learner: paste Korean text (subtitles, lyrics), and it finds every word you don't have in Anki yet and turns each one into a finished flashcard.

Bundle id: `com.sai.kkul`

## Replaces
Looking words up one by one in Yomichan and hand-making Anki cards.

## Main jobs
1. **Mine**: paste text → see the new words it contains, each in dictionary form (먹었어요 → 먹다) with level, translation and the source sentence. Words already anywhere in the Anki deck `Korean` (incl. subdecks) are left out.
2. **Add to Anki**: one click sends all checked words as notes with audio, sentence and picture. Every new word starts checked. *(Decided by the agent: a review list instead of fully silent adding, so analyzer mistakes can be unticked.)*
3. **Dictionaries**: import Yomichan/Yomitan `.zip` files, choose which one gives translations, frequency and pronunciation.

Plus **Settings**: AnkiConnect status, Pixabay key, deck names.

## Data
- **Dictionary**: title, kind (terms / frequency / pronunciation), revision, enabled, priority.
- **Entry** (imported, read-only): headword, reading, part of speech, level (초급/중급/고급), senses, frequency rank, pronunciation.
- **MinedWord**: lemma, surface form, sentence, level, full gloss, short gloss, audio file, image URL, status (new / known / added / skipped), Anki note id.
- **Session**: pasted text, date, words found.

## How it works
- **Finding words** *(decided by the agent)*: split the text, undo conjugation with Yomitan's own Korean deinflection rules (GPL-3.0, converted by `tools/gen-korean-rules.py`), let particles follow only nouns, and keep only forms an enabled dictionary has. Ties go to the easier KRDICT level, then the word as written, then the more common word. Grammar entries (문법‧표현) and particles are skipped. Swap in the Kiwi analyzer later if accuracy is poor.
- **Level**: KRDICT 초급/중급/고급 first. Otherwise CC100 frequency rank: up to 3,000 → Beginner, up to 10,000 → Intermediate, everything else → Advanced *(thresholds decided by the agent)*.
- **Decks**: `Korean::Kkul::1 Beginner`, `2 Intermediate`, `3 Advanced`, created if missing.
- **Translations**: English dictionaries (KRDICT) decide which words are found and give the main translation. A Japanese dictionary (KRDICT JP) only adds a second, Japanese translation (しせい【姿勢】) under it. *(The user's main language is English, second is Japanese.)*
- **Note type `Kkul Korean`**: fields Korean, Audio, Translation, Japanese, ShortTranslation, Sentence, Picture, Pronunciation, Level. Card 1: Korean + audio → full translation, sentence (target word in bold), picture, pronunciation. Card 2 (reverse): ShortTranslation → Korean + audio.
- **Short translation** *(decided by the agent)*: the first sense, cut at the first `;`, with parentheses removed and a 30-character limit. The user can edit it in the review list.
- **Audio**: macOS Korean voice (Yuna), saved as an audio file offline and uploaded to Anki.
- **Picture**: top Pixabay result attached automatically. The user can remove it before adding.
- **Duplicates**: AnkiConnect search `deck:Korean` on the lemma across all note types and fields.

## Shape
One window with tabs in the toolbar (Mine, Grammar; Stats planned), recent texts behind a clock button, dictionaries in Settings, macOS 26 or later, Intel and Apple Silicon. Local data in SwiftData. Works offline except pictures. No accounts.

## System hooks
AnkiConnect (Anki must be open with the add-on installed). Later: a Services/Share menu entry "Mine in Kkul".

## Reference
None. The source data is the user's own Yomichan dictionaries (KRDICT, CC100 frequency, IPA).

## Look
Native macOS 26 (Liquid Glass, toolbar tabs), made warm, inviting, and a little playful: a Honey accent (the icon's gold) on honey-tinted surfaces, soft corners, and short reward animations that never slow work down. Rules in design/DESIGN-SYSTEM.md. Hangul is set large and readable. Level badges: green for Beginner, orange for Intermediate, red for Advanced.

## Not in version one
- Other target languages than Korean.
- Mining from files, URLs or the clipboard automatically. Paste only.
- Editing existing Anki notes. Kkul adds notes, and reviews cards only through Anki's own scheduler (M11), never with its own due dates.

## Before first run
Open Anki once on this Mac, sync the `Korean` deck, and install AnkiConnect (add-on code `2055492159`).
