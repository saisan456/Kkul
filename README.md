# Kkul

**Kkul (꿀, "honey")** is a Mac app for learning Korean with Anki. Paste Korean text (subtitles, lyrics, an article, a screenshot) and Kkul finds every word you don't have in Anki yet, then turns each one into a finished flashcard with a translation, audio, an example sentence, a picture and the pronunciation. It also teaches grammar, one checkpoint at a time along a trail through Korea.

**[Download Kkul for Mac](https://github.com/saisan456/Kkul/releases/latest)** (free, macOS 26 or later). The first time you open it, macOS asks you to allow it: see [Install](#install).

## What you need

- macOS 26 or later, on Apple Silicon or Intel.
- [Anki](https://apps.ankiweb.net) with the AnkiConnect add-on (code `2055492159`), open while you add cards.
- Korean dictionaries. Kkul downloads free ones for you from its own selection (File > Download Dictionaries…), or you import your own Yomichan/Yomitan dictionaries in Settings > Dictionaries.

## Install

1. Download `Kkul-<version>.dmg` from the [latest release](https://github.com/saisan456/Kkul/releases/latest).
2. Open it and drag **Kkul** to **Applications**.
3. Open Kkul from Applications.

### "Apple could not verify Kkul"

Kkul is free and isn't notarized by Apple (that needs a paid developer account), so the first time you open it macOS stops it. Allow it once:

1. Open Kkul. When macOS says it can't verify it, click **Done**.
2. Open **System Settings > Privacy & Security** and scroll down to **Security**.
3. Next to "Kkul was blocked to protect your Mac", click **Open Anyway**.
4. Click **Open Anyway** again and enter your password or use Touch ID.

From then on Kkul opens normally.

Or, in Terminal:

```bash
xattr -dr com.apple.quarantine /Applications/Kkul.app
```

### After an update: hover lookup

Hover lookup reads the word under the pointer in other apps, which needs Accessibility permission. macOS ties that permission to the exact build, so after you update Kkul, hover lookup stops working until you grant it again:

1. Open **System Settings > Privacy & Security > Accessibility**.
2. Select **Kkul** and remove it with the **–** button.
3. Use hover lookup again and turn Kkul on when it asks.

## Build from source

Kkul is a Swift package with no Xcode project. With Xcode 26 installed:

```bash
git clone <this repository> && cd Kkul
./build.sh --open
```

`./build.sh` builds Kkul and installs it to `~/Applications/Kkul.app`. A copy you build yourself never shows the "could not verify" message. `./build.sh --release` makes the DMG for a release.

## License

Kkul is free software under the [GNU General Public License v3.0](LICENSE). You can use, study, share and change it; if you share a changed version, share its source under the same license.

## Credits

- **Grammar list:** the official grammar items, their levels, categories and related forms come from the National Institute of Korean Language (국립국어원), 「2017년 국제 통용 한국어 표준 교육과정 적용 연구(4단계)」, 어휘·문법 등급 목록 (revised 2020-11-17). The explanations and examples are written for Kkul.
- **Kiwi**, the Korean morphological analyzer by Minchul Lee and the Kiwi contributors ([github.com/bab2min/Kiwi](https://github.com/bab2min/Kiwi)), under the Apache License 2.0. Kkul links it in, so its [license](Licenses/Kiwi/LICENSE) and [notice](Licenses/Kiwi/NOTICE) ship with every copy. Its model is downloaded from Kiwi's own releases when you turn it on.
- **Pictures** for cards come from [Pixabay](https://pixabay.com), with your own API key.
- **Anki** and **AnkiConnect** do the flashcards; Kkul talks to them and bundles neither.
- **Dictionaries:** Kkul ships none. The ones it offers to download are built by `tools/build-dictionaries.py` and published as a [release](https://github.com/saisan456/Kkul/releases/tag/dictionaries-2026-12):
  - **KRDICT**, **KRDICT JP** and **발음** come from 한국어기초사전 (Basic Korean Dictionary) by the National Institute of Korean Language (국립국어원), [krdict.korean.go.kr](https://krdict.korean.go.kr), under [CC BY-SA 2.0 KR](https://creativecommons.org/licenses/by-sa/2.0/kr/). Kkul changes them into Yomitan's format and keeps the same license.
  - **Frequency (subtitles)** comes from Hermit Dave's [FrequencyWords](https://github.com/hermitdave/FrequencyWords) (OpenSubtitles 2018), under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). Kkul counts its word forms under their dictionary forms.
  - Dictionaries you import yourself keep their own terms.

