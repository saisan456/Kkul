import Foundation

/// The "Kkul Grammar" note type in Anki: one card per grammar point (S-025).
public enum GrammarNoteType {
    public static let name = "Kkul Grammar"
    public static let fields = ["Pattern", "Title", "Meaning", "Japanese", "Forms", "Notes", "Examples", "Source", "GrammarID"]

    public static let templates = [
        AnkiConnect.CardTemplate(
            name: "Pattern → Meaning",
            front: """
                <div class="title">{{Title}}</div>
                <div class="pattern">{{Pattern}}</div>
                """,
            back: """
                {{FrontSide}}
                <hr id="answer">
                <div class="meaning">{{Meaning}}</div>
                {{#Japanese}}<div class="japanese">{{Japanese}}</div>{{/Japanese}}
                {{#Forms}}<div class="section"><h4>How to attach</h4>{{Forms}}</div>{{/Forms}}
                {{#Examples}}<div class="section"><h4>Examples</h4>{{Examples}}</div>{{/Examples}}
                {{#Notes}}<div class="section notes"><h4>Notes</h4>{{Notes}}</div>{{/Notes}}
                <div class="source">{{Source}}</div>
                """),
    ]

    public static let css = """
        .card {
          font-family: -apple-system, "Apple SD Gothic Neo", "Noto Sans KR", "Malgun Gothic", sans-serif;
          font-size: 18px; line-height: 1.5; text-align: center; /* grid: ok, a CSS line height in the Anki card */
          color: #1d1d1f; background: #ffffff; padding: 24px 16px;
        }
        .nightMode .card, .night_mode .card, .card.nightMode, .card.night_mode { color: #f5f5f7; background: #1e1e1e; }
        .title { font-size: 16px; color: #8e8e93; text-transform: uppercase; letter-spacing: 1px; }
        .pattern { font-size: 32px; font-weight: 600; margin-top: 8px; }
        .meaning { font-size: 22px; margin: 12px auto; max-width: 600px; }
        .japanese { font-size: 18px; color: #6e6e73; font-family: "Hiragino Sans", -apple-system, sans-serif; }
        .nightMode .japanese, .night_mode .japanese { color: #aeaeb2; }
        .section { text-align: left; max-width: 600px; margin: 20px auto 0; }
        .section h4 { font-size: 13px; color: #8e8e93; text-transform: uppercase; letter-spacing: 1px; margin: 0 0 4px; }
        .section ul { margin: 0; padding-left: 1.2em; }
        .example .en { color: #6e6e73; font-size: 16px; }
        .nightMode .example .en, .night_mode .example .en { color: #aeaeb2; }
        .notes { font-size: 16px; }
        .source, .video { margin-top: 24px; font-size: 13px; color: #8e8e93; }
        hr#answer { border: none; border-top: 1px solid #d2d2d7; margin: 20px 0; }
        .nightMode hr#answer, .night_mode hr#answer { border-top-color: #3a3a3c; }
        """

    /// The field older versions called "Video".
    static let renamedFields = ["Video": "Source"]

    /// Creates the note type and the deck when they are missing. Never changes a note type someone
    /// edited, except to rename a field older versions named differently (Anki keeps its contents
    /// and updates the card templates that show it).
    public static func ensure(in anki: AnkiConnect, deck: String) async throws {
        if try await !anki.modelNames().contains(name) {
            try await anki.createModel(name: name, fields: fields, css: css, templates: templates)
        } else {
            let existing = try await anki.modelFieldNames(name)
            for (old, new) in renamedFields where existing.contains(old) && !existing.contains(new) {
                try await anki.renameField(model: name, from: old, to: new)
            }
        }
        if try await !anki.deckNames().contains(deck) {
            try await anki.createDeck(deck)
        }
    }

    /// The note for a grammar point. Text is HTML-escaped.
    public static func note(for point: GrammarPoint, in catalog: GrammarCatalog, deck: String) -> AnkiConnect.NewNote {
        func list(_ items: [String]) -> String {
            items.isEmpty ? "" : "<ul>" + items.map { "<li>\(NoteType.escape($0))</li>" }.joined() + "</ul>"
        }
        let examples = point.examples.map {
            "<div class=\"example\"><div class=\"ko\">\(NoteType.escape($0.ko))</div><div class=\"en\">\(NoteType.escape($0.en))</div></div>"
        }.joined()
        return AnkiConnect.NewNote(
            deck: deck, model: name,
            fields: [
                "Pattern": NoteType.escape(point.pattern),
                "Title": NoteType.escape(point.title),
                "Meaning": NoteType.escape(point.meaning),
                "Japanese": NoteType.escape(point.japanese ?? ""),
                "Forms": list(point.forms),
                "Notes": list(point.notes),
                "Examples": examples,
                "Source": NoteType.escape(source(of: point, in: catalog)),
                "GrammarID": point.id,
            ],
            tags: tags(for: point))
    }

    /// "NIKL Level 1 · #42 · 표현".
    static func source(of point: GrammarPoint, in catalog: GrammarCatalog) -> String {
        if let o = point.official { return "NIKL Level \(o.level) · #\(o.number) · \(o.category)" }
        #if PRIVATE_COURSE
        return "\(CourseNames.shortName) · \(catalog.lessonName(point.lesson))"
        #else
        return catalog.lessonName(point.lesson)
        #endif
    }

    /// Anki search for the Kkul grammar notes of these point ids (a point and
    /// an official item and the course point it's taught as share one card, under either id).
    /// Field searches can't go through `AnkiConnect.quoted`, which escapes the
    /// colon; grammar ids are only letters, digits, and hyphens.
    public static func search(ids: [String]) -> String {
        let terms = ids.filter { $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" } }
            .map { "\"GrammarID:\($0)\"" }.joined(separator: " OR ")
        return "\"note:\(name)\" (\(terms))"
    }

    public static func tags(for point: GrammarPoint) -> [String] {
        if let o = point.official { return ["kkul", "kkul::grammar", "kkul::nikl-level-\(o.level)"] }
        #if PRIVATE_COURSE
        return ["kkul", "kkul::grammar", "kkul::video-\(point.lesson)"]
        #else
        return ["kkul", "kkul::grammar"]
        #endif
    }

    /// Adds the points' notes, creating the note type and deck first. Returns, per point id, the note id or why it failed.
    public static func add(_ points: [GrammarPoint], catalog: GrammarCatalog, deck: String,
                           to anki: AnkiConnect) async throws -> [String: Result<Int, AnkiConnect.Failure>] {
        try await ensure(in: anki, deck: deck)
        let notes = points.map { note(for: $0, in: catalog, deck: deck) }
        let results = try await anki.addNotes(notes)
        return Dictionary(uniqueKeysWithValues: zip(points.map(\.id), results))
    }
}
