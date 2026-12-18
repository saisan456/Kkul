# Plan: Kkul gets its dictionaries for you

Today a new user has to find Korean Yomichan dictionaries somewhere online and import them in
Settings › Dictionaries. Most people will stop there. The goal: Kkul ships no dictionary, and
offers two equal ways to get them, in the tour and in Settings › Dictionaries:

- **Import your own** Yomichan/Yomitan dictionaries, as today.
- **Download from a selection**: a list of dictionaries Kkul knows work well, each with what it's
  for, its size, source and license. People tick the ones they want; nothing downloads unasked.

## What Kkul needs from dictionaries

| Role | Today (the owner's files) | What Kkul reads |
|---|---|---|
| English meanings, level | KRDICT (`krdict_v2.zip`) | glosses, and 초급/중급/고급 in the tags |
| Japanese line | KRDICT JP (`krdict-kr-jp.zip`) | per-sense lines like `1.しせい【姿勢】` |
| Pronunciation | 발음 (`ipa.zip`) | `ipa` term meta |
| Frequency (level fallback) | CC100 (`Frequency.CC100.Korean.zip`) | `freq` term meta |

Kkul undoes conjugation itself (Yomitan's Korean rules, or Kiwi), so plain dictionary-form
headwords are enough; it doesn't need the conjugated copies some community dictionaries add.

## Sources and licenses (checked 2026-12-18)

- **한국어기초사전 (KRDICT), NIKL.** Official full download at
  krdict.korean.go.kr › 사전 전체 내려받기: XML (63 MB) or JSON (85 MB), no login, updated
  2026-11-19. Its text is **CC BY-SA 2.0 KR**: anyone may reuse it, commercially too, with
  credit to NIKL, and a changed version must keep the same license. The download carries the
  translations in 11 languages (English and Japanese included), the levels and the
  pronunciation, so **one official source covers English, Japanese, level and pronunciation**.
  Its sound and picture files have their own terms; we don't use them.
- **The owner's current files** (Lyroxide's yomichan-ko-dic, Samuihasu's krdict-yomichan,
  the 발음 and CC100 files): no license stated, the first archived in 2023, some hosted on
  mega.nz. **We can't pass these on.**
- **Wiktionary-to-yomitan (yomidevs).** Tool MIT; the dictionaries are Wiktionary's content
  (CC BY-SA / GFDL). Has a Korean → English dictionary. A possible extra later, not needed.
- **Frequency: hermitdave/FrequencyWords** (OpenSubtitles 2018), content **CC BY-SA 4.0**.
  Its Korean list counts word forms (했어, 갔는데); the build counts them under their dictionary
  forms the way Kkul reads text (Kiwi, then the rules), in `Tests/KkulKitTests/FrequencyListBuilder.swift`.
  Replaces CC100 as the level fallback.

## Design

1. **We make the files; Kkul downloads them.** `tools/build-dictionaries.py` turns the official
   KRDICT XML into Kkul's dictionary format (Yomitan zip), in the same shapes Kkul reads today,
   so the importer stays as it is:
   - `KRDICT` (English): term, reading, tags `<part of speech> <level>`, English glosses.
   - `KRDICT JP`: the same lines the Japanese parser expects.
   - `발음`: `ipa` meta from KRDICT's pronunciation field.
   - `Frequency`: from the FrequencyWords Korean list.
   Each zip's `index.json` names the source, the license and NIKL as author.
2. **Hosted on the public repo** as a release `dictionaries-2026-12` with the four zips and a
   `SHA256SUMS`. Stable addresses, free, and separate from the app's release. Rebuilt when
   NIKL publishes a new download.
3. **In the app.** Next to **Import…**, a **Download Dictionaries…** button in the tour's
   Dictionaries step and in Settings › Dictionaries (each with a menu item and shortcut). Its sheet
   lists the selection, each with a checkbox, what it's for, size, source and license; the ones
   Kkul needs most come ticked, the rest are optional. Download fetches the ticked ones, checks the
   SHA-256, and imports through the existing importer with its progress rows. Ones already there
   show as added. The selection is a small list in the app (name, address, checksum, size), so a
   new dictionary is one more line.
4. **Credits.** README and Settings › Dictionaries name NIKL's 한국어기초사전 (CC BY-SA 2.0 KR)
   and FrequencyWords (CC BY-SA 4.0). The dictionary files don't ship in the DMG.

## Steps

1. Download the official XML once and look at its fields (translations, levels, pronunciation).
2. Write `tools/build-dictionaries.py`; build the four zips into a folder outside the repo.
3. Compare with the owner's dictionaries on a test store: the self-test's words and the
   tricky-word set (51/55 today) must score at least as well.
4. Publish the `dictionaries-2026-12` release with the zips and checksums.
5. Build the download sheet, the tour button, the menu item, a self-test check (against a local
   copy of the files, never the network in tests), snapshots.
6. Update the README: "Kkul downloads its dictionaries for you"; credits.

## Results (2026-12-18)

- Four zips: KRDICT (English) 1.2 MB and KRDICT JP 4.4 MB with 48,812 entries each, 발음 0.5 MB,
  Frequency (subtitles) 0.2 MB with 18,134 dictionary forms.
- Tricky-word set with the new files: Kiwi 51/55 (same as the owner's files), rules 38/55 (36 before).
  Every RealDictionaryTests check passes on them.
- Better: 지 in "공부한 지" is found; Japanese lines no longer come from the wrong word (감, 그, 집, 줄).
- Different: NIKL's 2026 levels changed some homographs (참 "break" 초급, 주 "note" 초급 and
  "week" 고급, 걸다 형용사 초급, 팬 "pan" 초급), so about 440 of 30,031 words show a different main
  meaning. That is NIKL's current data, as the live site shows; we keep it.
- An English gloss that is only the word romanized ("nyeon") falls back to the English definition.

## Open questions

- English from KRDICT alone, or add Wiktionary for words KRDICT lacks (slang, names)?
