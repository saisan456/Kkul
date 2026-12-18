#!/usr/bin/env python3
"""Builds the dictionaries Kkul offers to download, from NIKL's official 한국어기초사전 (KRDICT).

    python3 -I tools/build-dictionaries.py KRDICT_XML.zip OUT_FOLDER [LEMMAS.tsv]

KRDICT_XML.zip is the official download: krdict.korean.go.kr › 사전 전체 내려받기 › XML.
OUT_FOLDER gets Yomitan dictionaries and their checksums:

    KRDICT-English.zip        English meanings, part of speech and level (초급/중급/고급)
    KRDICT-Japanese.zip       Japanese equivalents, as "1.しせい【姿勢】" lines
    KRDICT-Pronunciation.zip  pronunciation in Hangul (사ː람)
    Frequency-Subtitles.zip   how common each word is, by rank (with LEMMAS.tsv)
    SHA256SUMS

LEMMAS.tsv ("하다<tab>count", most common first) comes from FrequencyWords' ko_full.txt
(github.com/hermitdave/FrequencyWords, film subtitles), read into dictionary forms by Kkul:
build KRDICT-English.zip first, then

    KKUL_FREQUENCY_BUILD="ko_full.txt|OUT_FOLDER/KRDICT-English.zip|LEMMAS.tsv" \
        swift test --filter FrequencyListBuilder

KRDICT's text is CC BY-SA 2.0 KR and FrequencyWords' lists CC BY-SA 4.0: credit them, and pass
changed versions on under the same license. Each dictionary's index.json says so. Uses only
Python's standard library.
"""
import hashlib, json, os, re, sys, zipfile
from datetime import date
from xml.etree import ElementTree

SOURCE = "https://krdict.korean.go.kr"
LICENSE = "CC BY-SA 2.0 KR (https://creativecommons.org/licenses/by-sa/2.0/kr/)"
AUTHOR = "National Institute of Korean Language (국립국어원), 한국어기초사전"
FREQUENCY_SOURCE = "https://github.com/hermitdave/FrequencyWords"
FREQUENCY_LICENSE = "CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/)"
FREQUENCY_AUTHOR = "Hermit Dave, FrequencyWords (OpenSubtitles 2018)"
LEVELS = {"초급": 900, "중급": 800, "고급": 700}
BANK_SIZE = 10_000


def feats(element):
    """The <feat att= val=> children of an element, as a dict (first value wins)."""
    out = {}
    for f in element.findall("feat"):
        out.setdefault(f.get("att"), (f.get("val") or "").strip())
    return out


def entries(xml_zip):
    """Every LexicalEntry of the download, as plain dicts, in file order."""
    with zipfile.ZipFile(xml_zip) as z:
        names = sorted((n for n in z.namelist() if n.endswith(".xml")), key=lambda n: int(n.split("_")[0]))
        for name in names:
            with z.open(name) as f:
                for _, element in ElementTree.iterparse(f):
                    if element.tag != "LexicalEntry":
                        continue
                    info = feats(element)
                    lemma = element.find("Lemma")
                    word = feats(lemma).get("writtenForm", "") if lemma is not None else ""
                    pronunciations = [feats(w).get("pronunciation", "") for w in element.findall("WordForm")
                                      if feats(w).get("type") == "발음"]
                    senses = []
                    for sense in element.findall("Sense"):
                        s = feats(sense)
                        equivalents = {}
                        for eq in sense.findall("Equivalent"):
                            e = feats(eq)
                            equivalents.setdefault(e.get("language"), (e.get("lemma", ""), e.get("definition", "")))
                        senses.append({"definition": s.get("definition", ""), "equivalents": equivalents})
                    yield {
                        "id": int(element.get("val") or 0),
                        "word": word,
                        "pos": info.get("partOfSpeech", ""),
                        "level": info.get("vocabularyLevel", ""),
                        "origin": info.get("origin", ""),
                        "pronunciation": next((p for p in pronunciations if p), ""),
                        "senses": senses,
                    }
                    element.clear()


def is_hangul(text):
    return bool(text) and all("가" <= ch <= "힣" for ch in text)


def tag(pos):
    """Tags are split on spaces, so "보조 동사" becomes "보조_동사"."""
    return pos.replace(" ", "_") if pos and pos != "품사 없음" else ""


INITIALS = "g kk n d tt r m b pp s ss - j jj ch k t p h".split()
MEDIALS = "a ae ya yae eo e yeo ye o wa wae oe yo u wo we wi yu eu ui i".split()
FINALS = ["", "k", "k", "k", "n", "n", "n", "t", "l", "k", "m", "l", "l", "l", "p", "l",
          "m", "p", "p", "t", "t", "ng", "t", "t", "k", "t", "p", "t"]
LIAISON = ["", "g", "kk", "ks", "n", "nj", "nh", "d", "r", "lg", "lm", "lb", "ls", "lt", "lp", "lh",
           "m", "b", "ps", "s", "ss", "", "j", "ch", "k", "t", "p", "h"]


def romanizations(word):
    """The word in Revised Romanization, without and with a final consonant carried over to a
    following vowel (거리 geori, 먹다 meokda, 먹어 meogeo)."""
    parts = [divmod(divmod(ord(ch) - 0xAC00, 28)[0], 21) + (divmod(ord(ch) - 0xAC00, 28)[1],) for ch in word]
    plain = carried = ""
    for i, (initial, medial, final) in enumerate(parts):
        start = INITIALS[initial].replace("-", "")
        plain += start + MEDIALS[medial] + FINALS[final]
        before_vowel = i + 1 < len(parts) and parts[i + 1][0] == 11
        carried += start + MEDIALS[medial] + (LIAISON[final] if before_vowel else FINALS[final])
    return {plain, carried}


def english_gloss(word, pronunciation, equivalent, definition):
    """The English equivalent, or the English definition where KRDICT gives only the word in
    romanization (년 "nyeon", 같이 "gachi") or no equivalent at all (너)."""
    flat = equivalent.lower().replace("-", "").replace(" ", "").replace("'", "")
    spoken = "".join(ch for ch in pronunciation if is_hangul(ch))
    romanized = romanizations(word) | (romanizations(spoken) if spoken else set())
    vowels = lambda text: re.findall(r"[aeiouwy]+", text)
    sounds_alike = re.fullmatch(r"[a-z]+", flat) and any(r[:1] == flat[:1] and vowels(r) == vowels(flat) for r in romanized)
    if definition and (not equivalent or "no equivalent" in equivalent or sounds_alike):
        return definition
    return equivalent


def english_rows(all_entries):
    for e in all_entries:
        if not is_hangul(e["word"]):
            continue
        glosses = [english_gloss(e["word"], e["pronunciation"], *s["equivalents"]["영어"]) for s in e["senses"] if "영어" in s["equivalents"]]
        glosses = [g for g in glosses if g]
        if not glosses:
            continue
        level = e["level"] if e["level"] in LEVELS else ""
        tags = " ".join(t for t in (tag(e["pos"]), level) if t)
        yield [e["word"], e["pronunciation"], tags, "", LEVELS.get(level, 600), glosses, e["id"], level]


def japanese_rows(all_entries):
    """One glossary string per entry, the shape Kkul's Japanese line reads: the headword (with its
    hanja), then per sense "1.equivalent" (or "(対訳語無し)"), the Korean and the Japanese definition."""
    for e in all_entries:
        if not is_hangul(e["word"]) or not any("일본어" in s["equivalents"] for s in e["senses"]):
            continue
        lines = [f"{e['word']} [{e['origin']}]" if e["origin"] else f"{e['word']} "]
        numbered = len(e["senses"]) > 1
        for i, s in enumerate(e["senses"], 1):
            equivalent, definition = s["equivalents"].get("일본어", ("", ""))
            if numbered:
                lines += [f"{i}.{equivalent}"] if equivalent else [f"{i}.", "(対訳語無し)"]
            else:
                lines.append(equivalent or "(対訳語無し)")
            lines += [line for line in (s["definition"], definition) if line]
        yield [e["word"], e["pronunciation"], tag(e["pos"]), "", 1, ["\n".join(lines)], e["id"], ""]


def pronunciation_rows(all_entries):
    seen = set()
    for e in all_entries:
        if not is_hangul(e["word"]) or not e["pronunciation"] or e["word"] in seen:
            continue
        seen.add(e["word"])
        yield [e["word"], "ipa", {"reading": e["word"], "transcriptions": [{"ipa": e["pronunciation"]}]}]


def frequency_rows(lemmas_tsv):
    with open(lemmas_tsv, encoding="utf-8") as f:
        words = [line.split("\t")[0] for line in f if line.strip()]
    for rank, word in enumerate((w for w in words if is_hangul(w)), 1):
        yield [word, "freq", {"value": rank, "displayValue": str(rank)}]


def write_dictionary(path, title, revision, description, rows, meta, author=AUTHOR, url=SOURCE, license=LICENSE):
    rows = list(rows)
    index = {"title": title, "format": 3, "revision": revision, "sequenced": not meta,
             "author": author, "url": url, "attribution": license, "description": description}
    if rows and rows[0][1:2] == ["freq"]:
        index["frequencyMode"] = "rank-based"
    prefix = "term_meta_bank" if meta else "term_bank"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("index.json", json.dumps(index, ensure_ascii=False, indent=1))
        for n, start in enumerate(range(0, len(rows), BANK_SIZE), 1):
            z.writestr(f"{prefix}_{n}.json", json.dumps(rows[start:start + BANK_SIZE], ensure_ascii=False))
        z.writestr("LICENSE.txt", f"{title}\n\nMade for Kkul from {author}, {url}.\n"
                                  f"Licensed {license}.\nChanges: converted to Yomitan format.\n")
    return len(rows)


def main():
    if len(sys.argv) not in (3, 4):
        sys.exit(__doc__)
    source, out = sys.argv[1], sys.argv[2]
    lemmas = sys.argv[3] if len(sys.argv) == 4 else None
    os.makedirs(out, exist_ok=True)
    all_entries = list(entries(source))
    revision = f"krdict-{date.today():%Y-%m-%d}"
    made = [
        ("KRDICT-English.zip", "KRDICT", "Korean → English: meanings, part of speech and level (초급, 중급, 고급).",
         english_rows, False),
        ("KRDICT-Japanese.zip", "KRDICT JP", "Korean → Japanese equivalents.", japanese_rows, False),
        ("KRDICT-Pronunciation.zip", "발음", "How Korean words are pronounced, in Hangul.", pronunciation_rows, True),
    ]
    sums = []
    jobs = [(file, title, revision, description, rows(all_entries), meta, {}) for file, title, description, rows, meta in made]
    if lemmas:
        jobs.append(("Frequency-Subtitles.zip", "Frequency (subtitles)", f"frequencywords-2018-{date.today():%Y-%m-%d}",
                     "How common each word is in film and TV subtitles, by rank (1 is the most common).",
                     frequency_rows(lemmas), True,
                     {"author": FREQUENCY_AUTHOR, "url": FREQUENCY_SOURCE, "license": FREQUENCY_LICENSE}))
    for file, title, revision, description, rows, meta, credit in jobs:
        path = os.path.join(out, file)
        count = write_dictionary(path, title, revision, description, rows, meta, **credit)
        digest = hashlib.sha256(open(path, "rb").read()).hexdigest()
        sums.append(f"{digest}  {file}")
        print(f"{file}: {count} entries, {os.path.getsize(path) / 1e6:.1f} MB")
    with open(os.path.join(out, "SHA256SUMS"), "w") as f:
        f.write("\n".join(sums) + "\n")
    print(f"{len(all_entries)} KRDICT entries read")


if __name__ == "__main__":
    main()
