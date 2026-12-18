import Foundation

/// The Kkul note type in Anki: fields, the two card templates, and styling (S-006).
public enum NoteType {
    public static let name = "Kkul Korean"
    public static let fields = ["Korean", "Audio", "Translation", "Japanese", "ShortTranslation", "Sentence", "Picture", "Pronunciation", "Level"]

    public static let templates = [
        AnkiConnect.CardTemplate(
            name: "Korean → English",
            front: """
                <div class="korean">{{Korean}}</div>
                <div class="audio">{{Audio}}</div>
                """,
            back: """
                {{FrontSide}}
                <hr id="answer">
                {{#Pronunciation}}<div class="pronunciation">[{{Pronunciation}}]</div>{{/Pronunciation}}
                <div class="translation">{{Translation}}</div>
                {{#Japanese}}<div class="japanese">{{Japanese}}</div>{{/Japanese}}
                {{#Sentence}}<div class="sentence">{{Sentence}}</div>{{/Sentence}}
                {{#Picture}}<div class="picture">{{Picture}}</div>{{/Picture}}
                <div class="level">{{Level}}</div>
                """),
        AnkiConnect.CardTemplate(
            name: "English → Korean",
            front: """
                <div class="short">{{ShortTranslation}}</div>
                {{#Picture}}<div class="picture">{{Picture}}</div>{{/Picture}}
                """,
            back: """
                {{FrontSide}}
                <hr id="answer">
                <div class="korean">{{Korean}}</div>
                <div class="audio">{{Audio}}</div>
                {{#Sentence}}<div class="sentence">{{Sentence}}</div>{{/Sentence}}
                """),
    ]

    public static let css = """
        .card {
          font-family: -apple-system, "Apple SD Gothic Neo", "Noto Sans KR", "Malgun Gothic", sans-serif;
          font-size: 20px; line-height: 1.5; text-align: center; /* grid: ok, a CSS line height in the Anki card */
          color: #1d1d1f; background: #ffffff; padding: 24px 16px;
        }
        .nightMode .card, .night_mode .card, .card.nightMode, .card.night_mode { color: #f5f5f7; background: #1e1e1e; }
        .korean { font-size: 48px; font-weight: 600; letter-spacing: 1px; }
        .short { font-size: 32px; font-weight: 500; }
        .pronunciation { color: #8e8e93; font-size: 18px; margin-top: 4px; }
        .translation { font-size: 22px; margin: 12px auto; max-width: 560px; }
        .translation ol { text-align: left; display: inline-block; margin: 0; padding-left: 1.4em; }
        .japanese { font-size: 18px; color: #6e6e73; margin: -4px auto 8px; font-family: "Hiragino Sans", -apple-system, sans-serif; }
        .nightMode .japanese, .night_mode .japanese { color: #aeaeb2; }
        .sentence { font-size: 20px; color: #48484a; margin: 16px auto 0; max-width: 600px; }
        .nightMode .sentence, .night_mode .sentence { color: #c7c7cc; }
        .sentence b { color: #0a84ff; font-weight: 600; }
        .picture img { max-width: 100%; max-height: 260px; border-radius: 12px; margin-top: 16px; }
        .level { margin-top: 20px; font-size: 13px; color: #8e8e93; text-transform: uppercase; letter-spacing: 1px; }
        hr#answer { border: none; border-top: 1px solid #d2d2d7; margin: 20px 0; }
        .nightMode hr#answer, .night_mode hr#answer { border-top-color: #3a3a3c; }
        """

    /// Creates the note type and the level decks when they are missing. An existing note type
    /// only gets the fields it lacks: Kkul never deletes fields or overwrites templates someone edited.
    public static func ensure(in anki: AnkiConnect, decks: [String]) async throws {
        if try await anki.modelNames().contains(name) {
            let existing = try await anki.modelFieldNames(name)
            let missing = fields.enumerated().filter { !existing.contains($0.element) }
            for (index, field) in missing {
                try await anki.addField(model: name, field: field, index: min(index, existing.count))
            }
            // An older Kkul note type: bring its cards up to date so the new fields show.
            if !missing.isEmpty {
                try await anki.updateTemplates(model: name, templates: templates)
                try await anki.updateStyling(model: name, css: css)
            }
        } else {
            try await anki.createModel(name: name, fields: fields, css: css, templates: templates)
        }
        let existingDecks = Set(try await anki.deckNames())
        for deck in decks where !existingDecks.contains(deck) {
            try await anki.createDeck(deck)
        }
    }

    /// The note's fields for a word. Text is HTML-escaped; the sentence bolds the word's form.
    public static func fields(korean: String, senses: [String], shortTranslation: String, sentence: String, form: String,
                              pronunciation: String, level: WordLevel, japanese: [String] = [],
                              audio: String = "", picture: String = "") -> [String: String] {
        let translation: String
        if senses.count > 1 {
            translation = "<ol>" + senses.map { "<li>\(escape($0))</li>" }.joined() + "</ol>"
        } else {
            translation = escape(senses.first ?? "")
        }
        var sentenceHTML = escape(sentence)
        let escapedForm = escape(form)
        if !form.isEmpty, let range = sentenceHTML.range(of: escapedForm) {
            sentenceHTML.replaceSubrange(range, with: "<b>\(escapedForm)</b>")
        }
        return [
            "Korean": escape(korean),
            "Audio": audio,
            "Translation": translation,
            "Japanese": escape(japanese.joined(separator: "、")),
            "ShortTranslation": escape(shortTranslation),
            "Sentence": sentenceHTML,
            "Picture": picture,
            "Pronunciation": pronunciation == korean ? "" : escape(pronunciation),
            "Level": level.title,
        ]
    }

    public static func tags(for level: WordLevel) -> [String] {
        ["kkul", "kkul::\(level.rawValue)"]
    }

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
