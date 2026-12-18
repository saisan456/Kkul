# Kkul glossary

One name per idea, everywhere: buttons, menus, titles, tooltips, errors, and Anki.

## Things

| Term | Means | Not |
| --- | --- | --- |
| Text | The Korean you paste in: subtitles, lyrics, anything | input, source, document |
| Word | One vocabulary item in dictionary form (먹다), found in the text | vocab, term, lemma, token, entry |
| Form | How the word appeared in the text (먹었어요) | surface, inflection, conjugation |
| Sentence | The line of the text where the word first appeared, with the word in bold | example, context, source sentence |
| Translation | All English meanings from the dictionary | definition, gloss, meaning |
| Japanese | The second translation, from KRDICT JP, shown under the English one | second translation, JP |
| Short Translation | One short English meaning, used on the reverse card | gloss, summary, simplified translation |
| Level | Beginner, Intermediate, or Advanced | difficulty, grade, tier, rank |
| Dictionary | An imported Yomichan `.zip` (KRDICT, CC100, IPA) | dictionary file, database, source |
| Text (saved) | One paste with its results, listed in Recent Texts and All Texts (`MiningSession` in code) | session, run, scan, history item |
| Card | One side of an Anki note to review. Each word makes two: Korean → English, and the reverse card English → Korean | flashcard (on screen), note (except in Anki terms) |
| Status | How well you know a word: New (never met before), Seen (met in an earlier text or a lookup), Learning (in your Anki deck), Known (you marked it), Ignored (you unticked it) | state, knowledge, familiarity |
| Score | How much of a text you understand: Known and Learning words, counting every time a word appears | coverage, comprehension, readability |
| Reverse Card | The English → Korean card, which uses the short translation | reversed card, production card, back card |

## Word states

| Term | Means | Not |
| --- | --- | --- |
| New | Not anywhere in the `Korean` deck yet. Ticked for adding by default | unknown, fresh |
| Already in Anki | Found in the `Korean` deck, so hidden | duplicate, known, existing |
| Skipped | You unticked it. Stays unticked in later sessions | ignored, excluded, rejected |
| Added | Sent to Anki in this session | imported, saved, exported |
| Not in Dictionary | No dictionary has it, so it can't be added | unknown, missing, unmatched |

## Actions

| Term | Means | Not |
| --- | --- | --- |
| Find Words | Analyze the pasted text (⌘↩) | scan, analyze, mine, parse |
| Add to Anki | Send the ticked new words as notes (⌘⇧↩) | export, send, sync, create cards |
| Import Dictionary… | Pick a Yomichan `.zip` to add | load, add dictionary, open |
| Remove Dictionary | Delete an imported dictionary from Kkul. It can be imported again | delete, uninstall |
| Retry | Check the connection to Anki again | reconnect, refresh |

## Anki status

| Term | Means |
| --- | --- |
| Connected to Anki | AnkiConnect answered with a supported version |
| Anki Isn't Open | Nothing answers at the AnkiConnect address |
| AnkiConnect Isn't Installed | Something answered, but not AnkiConnect, or the version is too old |
