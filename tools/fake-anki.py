#!/usr/bin/env python3
"""A fake AnkiConnect for self-tests and snapshots, so they never touch the real Anki.

Usage: tools/fake-anki.py PORT [STATE.json] [--review-sample]
Starts with a "Korean" deck holding 먹다 and 학교 (a Basic note each). Writes its
state (decks, models, notes, media, reviews) to STATE.json after every request, so tests can
check what Kkul sent. --review-sample adds a few Kkul cards to study (snapshots).

Also answers the review API (JSON-RPC 2.0 at POST /api/v1) with a tiny scheduler:
every note has one card; Again and Hard keep it in learning, Good and Easy finish it for today.
"""
import base64, json, re, struct, sys, zlib
from urllib.parse import urlparse, parse_qs
from http.server import BaseHTTPRequestHandler, HTTPServer

args = [a for a in sys.argv[1:] if not a.startswith("--")]
port = int(args[0])
state_path = args[1] if len(args) > 1 else None
decks = {"Default", "Korean", "Korean::Vocab"}
models = {"Basic": ["Front", "Back"]}
templates = {}
notes = [
    {"id": 1, "deck": "Korean::Vocab", "model": "Basic", "fields": {"Front": "<b>먹다</b>", "Back": "eat"}, "tags": []},
    {"id": 2, "deck": "Korean", "model": "Basic", "fields": {"Front": "학교", "Back": "school"}, "tags": []},
]
media = {}
if "--review-sample" in sys.argv:
    decks.update({"Korean::Kkul", "Korean::Kkul::1 Beginner", "Korean::Kkul::2 Intermediate", "Korean::Kkul::Grammar", "Core 2k"})
    models["Kkul Korean"] = ["Korean", "Audio", "Translation", "Japanese", "ShortTranslation", "Sentence", "Picture", "Pronunciation", "Level"]
    for i, (kr, en, jp, sent, deck) in enumerate([
        ("편의점", "convenience store", "コンビニ", "<b>편의점</b>에 가요.", "Korean::Kkul::1 Beginner"),
        ("고양이", "cat", "ねこ【猫】", "<b>고양이</b>가 창가에서 자요.", "Korean::Kkul::1 Beginner"),
        ("그리움", "longing; yearning", "なつかしさ", "<b>그리움</b>이 밀려와요.", "Korean::Kkul::2 Intermediate"),
    ]):
        notes.append({"id": 100 + i, "deck": deck, "model": "Kkul Korean", "tags": ["kkul"], "fields": {
            "Korean": kr, "Audio": f"[sound:kkul-{i}.wav]", "Translation": en, "Japanese": jp, "ShortTranslation": en,
            "Sentence": sent, "Picture": "", "Pronunciation": "", "Level": "Beginner"}})
        media[f"kkul-{i}.wav"] = 0
    # Core 2k in lessons, to show folders in the deck list.
    decks.update({"Core 2k::Lesson 01", "Core 2k::Lesson 02", "Core 2k::Lesson 02::Review"})
    for i, (kr, en) in enumerate([("사과", "apple"), ("바다", "sea")]):
        notes.append({"id": 200 + i, "deck": f"Core 2k::Lesson 0{i + 1}", "model": "Basic", "tags": [], "fields": {"Front": kr, "Back": en}})

# The review API's scheduler state: card id → {"note", "queue", "done"}; the selected deck; undo snapshots.
cards, selected, undo_stack, reviews, syncs = {}, [None], [], [], []

def sync_cards():
    for n in notes:
        cid = str(90000 + n["id"])
        if cid not in cards: cards[cid] = {"note": n["id"], "queue": "new", "done": False}
    ids = {str(90000 + n["id"]) for n in notes}
    for cid in list(cards):
        if cid not in ids: del cards[cid]

def note_of(cid):
    return next(n for n in notes if n["id"] == cards[cid]["note"])

def due_in(deck):
    return [cid for cid, c in cards.items() if not c["done"] and in_deck(note_of(cid), deck)]

def card(cid):
    if cid not in cards: raise RpcError(1001, "Card not found")
    return cards[cid]

class RpcError(Exception):
    def __init__(self, code, message): super().__init__(message); self.code = code

def counts_of(ids):
    q = [cards[c]["queue"] for c in ids]
    return q.count("new"), q.count("learning"), q.count("review")

def render(cid):
    n = note_of(cid)
    f = n["fields"]
    if n["model"] == "Kkul Korean":
        q = f'<div class="kr">{f["Korean"]}</div>[anki:play:q:0]'
        a = (q + '<hr id=answer><div class="mean">' + f["Translation"] + '</div><div class="jp">' + f["Japanese"]
             + '</div><div class="sent">' + f["Sentence"] + '</div>')
        css = ".card { font-family: -apple-system; font-size: 20px; text-align: center; } .kr { font-size: 44px; } .jp, .sent { color: #7A5F49; }"
    else:
        order = models.get(n["model"], list(f))
        q = f.get(order[0], "")
        a = q + "<hr id=answer>" + " ".join(f.get(k, "") for k in order[1:])
        css = ".card { font-family: arial; font-size: 20px; text-align: center; }"
    return {"cardId": cid, "questionHtml": q, "answerHtml": a, "css": css}

def review(method, p):
    sync_cards()
    if method == "collection.get": return {"profile": "User 1"}
    if method == "decks.list":
        return [{"id": str(i + 1), "name": d, "kind": "normal", "presetId": "1"} for i, d in enumerate(sorted(decks))]
    if method == "decks.getCounts":
        name = p["deck"]["name"]
        if name not in decks: raise RpcError(1001, "Deck not found")
        n, l, r = counts_of(due_in(name))
        return {"deckId": "1", "new": n, "learning": l, "review": r, "total": n + l + r}
    if method == "application.navigate":
        selected[0] = (p.get("deck") or {}).get("name"); return None
    if method == "scheduling.getQueue":
        ids = due_in(selected[0] or "Default")
        ordered = [c for c in ids if cards[c]["queue"] != "new"] + [c for c in ids if cards[c]["queue"] == "new"]
        n, l, r = counts_of(ids)
        return {"cards": [{"cardId": c, "queue": cards[c]["queue"]} for c in ordered[:p.get("fetchLimit", 1)]],
                "newCount": n, "learningCount": l, "reviewCount": r}
    if method == "cards.render": card(p["id"]); return render(p["id"])
    if method == "cards.get":
        card(p["id"]); n = note_of(p["id"])
        return {"id": p["id"], "noteId": str(n["id"]), "deck": {"id": "1", "name": n["deck"]}}
    if method == "notes.get":
        n = next((n for n in notes if str(n["id"]) == p["id"]), None)
        if not n: raise RpcError(1001, "Note not found")
        return {"id": str(n["id"]), "noteType": {"id": "1", "name": n["model"]}, "fields": n["fields"], "tags": n["tags"]}
    if method == "scheduling.predict":
        c = card(p["cardId"])
        labels = [("again", "<1m"), ("hard", "<6m"), ("good", "<10m"), ("easy", "4d")] if c["queue"] == "new" else \
                 [("again", "<1m"), ("hard", "8m"), ("good", "1d"), ("easy", "3d")]
        return {"cardId": p["cardId"], "source": "scheduler", "stateToken": f"t-{p['cardId']}-{c['queue']}-{len(syncs)}",
                "answers": [{"rating": r, "label": "\u2068" + l + "\u2069", "interval": None} for r, l in labels]}
    if method == "scheduling.answer":
        c = card(p["cardId"])
        if p.get("stateToken") != f"t-{p['cardId']}-{c['queue']}-{len(syncs)}": raise RpcError(1008, "Prediction/conversion token is stale.")
        undo_stack.append(json.loads(json.dumps(cards)))
        if p["rating"] in ("again", "hard"): c["queue"] = "learning"
        else: c["done"] = True
        reviews.append({"cardId": p["cardId"], "rating": p["rating"], "elapsedMs": p.get("elapsedMs", 0)})
        return {"cardId": p["cardId"], "reviewId": str(len(reviews)), "scheduling": {}}
    if method == "collection.undo":
        if not undo_stack: raise RpcError(1009, "Nothing to undo")
        cards.clear(); cards.update(undo_stack.pop()); reviews.pop()
        return {"operationId": "op1", "method": "collection.undo", "session": None}
    if method == "collection.sync":
        syncs.append(0)
        return {"operationId": f"sync{len(syncs)}", "method": "collection.sync", "session": None}
    if method == "operations.get":
        if p["operationId"].startswith("sync"):
            # Running on the first ask, done on the next: like a quick real sync. Like the real add-on,
            # a sync reopens the collection, so every earlier answer token is stale.
            syncs[-1] += 1
            return {"operationId": p["operationId"], "state": "running" if syncs[-1] < 2 else "succeeded"}
        return {"operationId": p["operationId"], "state": "succeeded"}
    if method == "media.get":
        if p["filename"] not in media: raise RpcError(1001, "Media not found")
        return {"filename": p["filename"], "data": base64.b64encode(b"\0" * media[p["filename"]]).decode()}
    raise RpcError(-32601, "Method not found")

def in_deck(note, deck):
    return note["deck"] == deck or note["deck"].startswith(deck + "::")

def add_note(p):
    n = p["note"]
    deck, model, fields = n["deckName"], n["modelName"], n["fields"]
    if deck not in decks: raise Exception(f"deck was not found: {deck}")
    if model not in models: raise Exception(f"model was not found: {model}")
    # Like AnkiConnect: a field the note type doesn't have is dropped.
    fields = {k: v for k, v in fields.items() if k in models[model]}
    first = fields.get(models[model][0], "")
    if any(x["deck"] == deck and x["model"] == model and x["fields"].get(models[model][0]) == first for x in notes):
        raise Exception("cannot create note because it is a duplicate")
    nid = max([5000] + [x["id"] + 1 for x in notes])
    notes.append({"id": nid, "deck": deck, "model": model, "fields": fields, "tags": n.get("tags", [])})
    return nid

def perform(action, p):
    if action == "version": return 6
    if action == "deckNames": return sorted(decks)
    if action == "createDeck": decks.add(p["deck"]); return 1
    if action == "modelNames": return sorted(models)
    if action == "modelFieldNames":
        if p["modelName"] not in models: raise Exception("model was not found")
        return models[p["modelName"]]
    if action == "createModel":
        if p["modelName"] in models: raise Exception("Model name already exists")
        models[p["modelName"]] = p["inOrderFields"]
        templates[p["modelName"]] = [t["Name"] for t in p.get("cardTemplates", [])]
        return {}
    if action == "modelFieldRename":
        fields, old, new = models[p["modelName"]], p["oldFieldName"], p["newFieldName"]
        if old not in fields: raise Exception("field was not found")
        fields[fields.index(old)] = new
        for n in notes:
            if n["model"] == p["modelName"] and old in n["fields"]: n["fields"][new] = n["fields"].pop(old)
        return None
    if action == "modelFieldAdd":
        models[p["modelName"]].insert(p["index"], p["fieldName"]); return None
    if action in ("updateModelTemplates", "updateModelStyling", "guiBrowse"): return None
    if action == "findNotes":
        if "GrammarID:" in p["query"]:
            ids = set(re.findall(r'GrammarID:([^\s)"]+)', p["query"]))
            return [n["id"] for n in notes if n["model"] == "Kkul Grammar" and n["fields"].get("GrammarID") in ids]
        deck = p["query"].replace("deck:", "").replace('"', "").replace("\\", "")
        return [n["id"] for n in notes if in_deck(n, deck)]
    if action == "notesInfo":
        ids = set(p["notes"])
        out = []
        for n in notes:
            if n["id"] in ids:
                order = models.get(n["model"], list(n["fields"]))
                out.append({"noteId": n["id"], "modelName": n["model"], "tags": n["tags"],
                            "fields": {k: {"value": n["fields"].get(k, ""), "order": i} for i, k in enumerate(order)}})
        return out
    if action == "multi":
        results = []
        for a in p["actions"]:
            try: results.append({"result": add_note(a["params"]), "error": None})
            except Exception as e: results.append({"result": None, "error": str(e)})
        return results
    if action == "deleteNotes":
        ids = set(p["notes"])
        notes[:] = [n for n in notes if n["id"] not in ids]
        return None
    if action == "storeMediaFile":
        size = len(base64.b64decode(p["data"])) if "data" in p else (1 if "url" in p else 0)
        media[p["filename"]] = size
        return p["filename"]
    raise Exception("unsupported action")

def png(seed):
    """A 64x64 solid-color PNG, its color picked from the text, for picture thumbnails."""
    h = zlib.crc32(seed.encode())
    color = bytes([80 + h % 150, 80 + (h >> 8) % 150, 80 + (h >> 16) % 150])
    raw = b"".join(b"\x00" + color * 64 for _ in range(64))
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 64, 64, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))

class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        # A fake Pixabay: /api/?key=…&q=… answers one hit; /img/<q>.png serves it. "nopicture" has no hits.
        url = urlparse(self.path)
        if url.path.startswith("/api"):
            q = parse_qs(url.query)
            if q.get("key", [""])[0] != "testkey":
                self.send_response(400); self.end_headers(); self.wfile.write(b"[ERROR 400] Invalid or missing API key"); return
            query = q.get("q", [""])[0]
            hits = [] if query == "nopicture" else [{"webformatURL": f"http://127.0.0.1:{port}/img/{query}.png"}]
            data = json.dumps({"total": len(hits), "hits": hits}).encode()
            ctype = "application/json"
        elif url.path.startswith("/img/"):
            data, ctype = png(url.path), "image/png"
        else:
            self.send_response(404); self.end_headers(); return
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if self.path.startswith("/api/v1"):
            try: reply = {"jsonrpc": "2.0", "id": body.get("id"), "result": review(body["method"], body.get("params", {}))}
            except RpcError as e: reply = {"jsonrpc": "2.0", "id": body.get("id"), "error": {"code": e.code, "message": str(e)}}
        else:
            try: reply = {"result": perform(body["action"], body.get("params", {})), "error": None}
            except Exception as e: reply = {"result": None, "error": str(e)}
        # State first, then the reply: a check that reads the file right after must see this request.
        if state_path:
            with open(state_path, "w") as f:
                json.dump({"decks": sorted(decks), "models": models, "templates": templates,
                           "notes": notes, "media": media, "reviews": reviews, "syncs": len(syncs)}, f, ensure_ascii=False)
        data = json.dumps(reply, ensure_ascii=False).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)
    def log_message(self, *args): pass

HTTPServer(("127.0.0.1", port), Handler).serve_forever()
