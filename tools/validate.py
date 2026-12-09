#!/usr/bin/env python3
"""Validate a playbook file against the spec and the critique rules. Standard library only.

    python3 tools/validate.py playbooks/local-service-fleet-qualification.json
Exit code 0 = clean, 1 = problems (listed one per line). Notes (open questions, unpriced steps, soft
suggestions) print after the problems with a leading "note:" and never change the exit code.
"""
import json, re, sys, os

NODE_TYPES = {"source", "segment", "signal", "method", "message", "decision", "destination", "outcome", "note"}
EDGE_KINDS = {"asks", "splits", "receives", "answered_by", "then", "fallback", "fan_out", "decides", "routes", "feeds", "yields"}
METHOD_KINDS = {"database", "scraper", "ai", "formula", "human"}
SHAPES = {"rect", "round", "diamond"}
STATUSES = {"draft", "in_review", "approved", "building", "live"}
_ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")


def _schema_keys():
    """Known keys per object, read from schema.json so the two never drift; empty when the file is missing."""
    try:
        with open(os.path.join(_ROOT, "schema.json")) as f: s = json.load(f)
    except Exception: return {}
    defs = s.get("$defs") or s.get("definitions") or {}
    def props(d):
        if "$ref" in d: d = defs.get(d["$ref"].split("/")[-1], {})
        return set((d.get("properties") or {}).keys())
    out = {"top": props(s)}
    for k in ("nodes", "edges", "containers", "stacks", "risks", "questions"):
        out[k] = props((s.get("properties", {}).get(k) or {}).get("items") or {})
    return out


KNOWN = _schema_keys()
_STAND_IN_KEYS = ("plain", "answer", "detail")
SYSTEM_DESC_PLACEHOLDER = "What this customer receives, one or two sentences."


def _placeholders():
    """Sentences the template and the patterns ship as stand-ins. A playbook that still carries one is not finished."""
    out = {SYSTEM_DESC_PLACEHOLDER, "One line."}
    try:
        with open(os.path.join(_ROOT, "playbooks", "_template.json")) as f: t = json.load(f)
        c = t.get("client") or {}
        out |= {t.get("goal"), t.get("summary"), c.get("headline"), c.get("summary")}
        out |= set(t.get("assumptions") or [])
        out |= {r.get("text") for r in t.get("risks") or [] if isinstance(r, dict)}
    except Exception: pass
    try: names = sorted(os.listdir(os.path.join(_ROOT, "patterns")))
    except Exception: names = []
    for name in names:
        if not name.endswith(".json"): continue
        try:
            with open(os.path.join(_ROOT, "patterns", name)) as f: pat = json.load(f)
        except Exception: continue
        out |= set(pat.get("stand_ins") or [])  # a pattern names the sentences it ships as stand-ins; its other plains are real
    return {s.strip() for s in out if isinstance(s, str) and s.strip()}


PLACEHOLDERS = _placeholders()


def placeholder_hits(m):
    """(where, sentence) for every stand-in sentence from the template or a pattern that was never rewritten."""
    hits = []
    def chk(where, v):
        if isinstance(v, str) and v.strip() in PLACEHOLDERS: hits.append((where, v.strip()))
    chk("goal", m.get("goal")); chk("summary", m.get("summary"))
    c = m.get("client") or {}
    if isinstance(c, dict): chk("client.headline", c.get("headline")); chk("client.summary", c.get("summary"))
    for i, a in enumerate(m.get("assumptions") or []): chk(f"assumptions[{i}]", a)
    for i, r in enumerate(m.get("risks") or []):
        if isinstance(r, dict): chk(f"risks[{i}].text", r.get("text"))
    if isinstance(m.get("brief"), str) and re.search(r"^One line\.$", m["brief"], re.M): hits.append(("brief", "One line."))
    for n in m.get("nodes") or []:
        if isinstance(n, dict):
            for k in _STAND_IN_KEYS: chk(f"{n.get('id')}.{k}", n.get(k))
    for k in ("containers", "stacks"):
        for c in m.get(k) or []:
            if isinstance(c, dict): chk(f"{c.get('id')}.plain", c.get("plain"))
    return hits


def unknown_keys(m):
    """Keys the spec does not read: a typo, or a field that belongs elsewhere. Keys starting with _ are the page's own."""
    out = []
    if not KNOWN: return out
    def chk(where, obj, known):
        if not isinstance(obj, dict) or not known: return
        stray = sorted(k for k in obj if k not in known and not str(k).startswith("_"))
        if stray: out.append(f"{where}: unknown key(s) {', '.join(stray)}; nothing reads them (a typo, or a field that belongs elsewhere)")
    chk("top level", m, KNOWN.get("top"))
    for n in m.get("nodes") or []: chk(f"node {n.get('id') if isinstance(n, dict) else '?'}", n, KNOWN.get("nodes"))
    for i, e in enumerate(m.get("edges") or []): chk(f"edge {e.get('from')}->{e.get('to')}" if isinstance(e, dict) else f"edges[{i}]", e, KNOWN.get("edges"))
    for k, label in (("containers", "container"), ("stacks", "stack"), ("questions", "question")):
        for x in m.get(k) or []: chk(f"{label} {x.get('id') if isinstance(x, dict) else '?'}", x, KNOWN.get(k))
    for i, r in enumerate(m.get("risks") or []): chk(f"risks[{i}]", r, KNOWN.get("risks"))
    return out

def load_adapter(platform):
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "adapters", f"{platform}.json")
    try:
        with open(path) as f: return json.load(f)
    except Exception: return None

FIELD_TYPES = {"text", "number", "currency", "date", "url", "email", "phone", "picklist", "multi_picklist", "bool"}
WRITES = {"never", "if_blank", "always", "append"}
ROLES = {"input", "output", "both"}
FIELD_STATUSES = {"planned", "attached", "tested", "live"}
FIELD_KEYS = {"id", "object", "label", "crm_name", "type", "format", "options", "example", "role", "write", "when", "filled_by", "needs", "inherits", "source_hint", "comment", "status"}
COLUMN_KEY = re.compile(r"[a-z][a-z0-9_]*")


def field_object(f):
    return f.get("object") or (f["id"].split(".")[0] if "." in str(f.get("id", "")) else None)


def method_fills(m, ids, fids):
    """method id -> set of field ids it produces: filled_by, the signals it answers (following fallbacks), the lookup it applies."""
    out = {}
    def add(nid, fid): out.setdefault(nid, set()).add(fid)
    for f in fids.values():
        fb = f.get("filled_by"); fb = fb if isinstance(fb, list) else ([fb] if fb else [])
        for nid in fb: add(nid, f["id"])
    edges = m.get("edges", [])
    for s in ids.values():
        if s.get("type") != "signal" or not s.get("fills"): continue
        queue = [e.get("to") for e in edges if e.get("from") == s["id"] and e.get("kind") == "answered_by"]; seen = set()
        while queue:
            nid = queue.pop(0)
            if nid in seen or nid not in ids: continue
            seen.add(nid)
            for fid in s["fills"]: add(nid, fid)
            queue += [e.get("to") for e in edges if e.get("from") == nid and e.get("kind") == "fallback"]
    for k, lk in (m.get("lookups") or {}).items():
        if isinstance(lk, dict) and lk.get("to"):
            for n in ids.values():
                if n.get("lookup") == k: add(n["id"], lk["to"])
    return out


def validate_registry(m, ids, base=None):
    """The field registry: objects[], fields[], picklists{}, lookups{}, signal.fills, method.picklist/lookup/inherits. Errors only; notes live in notes()."""
    p = []
    objs = m.get("objects") or []; fields = m.get("fields") or []
    pls = m.get("picklists") or {}; lks = m.get("lookups") or {}
    if not (objs or fields or pls or lks): return p
    oids = set()
    for o in objs:
        if not isinstance(o, dict) or not o.get("id"): p.append(f"objects: an entry has no id: {o}"); continue
        if o["id"] in oids: p.append(f"object {o['id']}: duplicate id")
        oids.add(o["id"])
    for o in objs:
        if isinstance(o, dict) and o.get("parent") and o["parent"] not in oids: p.append(f"object {o.get('id')}: parent {o['parent']} is not in objects[]")
    ckeys = set()
    for c in m.get("field_columns") or []:
        if not isinstance(c, dict) or not c.get("key"): p.append(f"field_columns: an entry has no key: {c}"); continue
        k = str(c["key"])
        if not COLUMN_KEY.fullmatch(k): p.append(f"field_columns: key {k} must be lowercase letters, digits and underscores, starting with a letter")
        elif k in FIELD_KEYS: p.append(f"field_columns: key {k} is a built-in field key, not a custom column")
        if k in ckeys: p.append(f"field_columns: duplicate key {k}")
        if not c.get("label"): p.append(f"field_columns: column {k} has no label")
        ckeys.add(k)
    fids = {}
    for f in fields:
        if not isinstance(f, dict) or not f.get("id"): p.append(f"fields: an entry has no id: {f}"); continue
        if f["id"] in fids: p.append(f"field {f['id']}: duplicate id")
        fids[f["id"]] = f
    for fid, f in fids.items():
        obj = field_object(f)
        if objs and (not obj or obj not in oids): p.append(f"R2: field {fid}: object {obj or '?'} is not in objects[] (ids read <object>.<name>)")
        if f.get("type") and f["type"] not in FIELD_TYPES: p.append(f"field {fid}: type is one of {sorted(FIELD_TYPES)}")
        if f.get("write") and f["write"] not in WRITES: p.append(f"field {fid}: write is one of {sorted(WRITES)}")
        if f.get("role") and f["role"] not in ROLES: p.append(f"field {fid}: role is one of {sorted(ROLES)}")
        if f.get("status") and f["status"] not in FIELD_STATUSES: p.append(f"field {fid}: status is one of {sorted(FIELD_STATUSES)}")
        if f.get("type") in ("picklist", "multi_picklist") and not f.get("options"): p.append(f"R4: field {fid}: a {f['type']} names its picklist in options")
        if f.get("options") and f["options"] not in pls: p.append(f"R4: field {fid}: options names picklist {f['options']}, which is not in picklists")
        fb = f.get("filled_by"); fb = fb if isinstance(fb, list) else ([fb] if fb else [])
        for nid in fb:
            if nid not in ids and not any(s.get("id") == nid for s in (m.get("stacks") or [])): p.append(f"R2: field {fid}: filled_by names unknown card {nid}")
        for need in f.get("needs") or []:
            if need not in fids: p.append(f"R2: field {fid}: needs unknown field {need}")
        if f.get("inherits") and f["inherits"] not in fids: p.append(f"R2: field {fid}: inherits unknown field {f['inherits']}")
        w = f.get("when")
        if w:
            if not isinstance(w, dict) or not w.get("field"): p.append(f"field {fid}: when needs a field and one of in / not_in / blank")
            elif w["field"] not in fids: p.append(f"R2: field {fid}: when names unknown field {w['field']}")
            else:
                other = fids[w["field"]]; opt = pls.get(other.get("options") or "") if other.get("options") else None
                vals = {str(v.get("value") if isinstance(v, dict) else v) for v in (opt or {}).get("values", [])} if opt else None
                if vals:
                    for v in list(w.get("in") or []) + list(w.get("not_in") or []):
                        if str(v) not in vals: p.append(f"R5: field {fid}: when says {w['field']} is '{v}', but picklist {other['options']} has no such value (raise it as a question)")
    # R1: every output field is filled by something
    filled = set()
    for f in fids.values():
        fb = f.get("filled_by"); fb = fb if isinstance(fb, list) else ([fb] if fb else [])
        if fb: filled.add(f["id"])
        if f.get("inherits"): filled.add(f["id"])
    for n in ids.values():
        for fid in n.get("fills") or []:
            if fid not in fids: p.append(f"R2: {n['id']}: fills unknown field {fid}")
            else: filled.add(fid)
        if n.get("picklist") and n["picklist"] not in pls: p.append(f"{n['id']}: picklist {n['picklist']} is not in picklists")
        if n.get("lookup") and n["lookup"] not in lks: p.append(f"{n['id']}: lookup {n['lookup']} is not in lookups")
        if n.get("inherits") and n["inherits"] not in fids: p.append(f"{n['id']}: inherits unknown field {n['inherits']}")
        for fr in n.get("fields") or []:
            if isinstance(fr, str) and fr not in fids: p.append(f"R2: {n['id']}: fields names unknown field {fr}")
    for lk_id, lk in lks.items():
        for k in ("from", "to"):
            if lk.get(k) and lk[k] not in fids: p.append(f"lookup {lk_id}: {k} names unknown field {lk[k]}")
        if lk.get("to") in fids: filled.add(lk["to"])
    for f in fids.values():
        if (f.get("role") or "output") != "input" and (f.get("write") or "if_blank") != "never" and f["id"] not in filled:
            p.append(f"R1: field {f['id']} ({f.get('label', '')}) is an output nothing fills: add filled_by, a signal with fills, a lookup, or inherits")
    # R3: every filled output reaches a destination on its object; an object with no destination listing any of its fields is left alone
    listed = set()
    for n in ids.values():
        if n.get("type") == "destination":
            for fr in n.get("fields") or []:
                fid = fr if isinstance(fr, str) else (fr or {}).get("id")
                if fid in fids: listed.add(fid)
    objs_with_dest = {field_object(fids[fid]) for fid in listed}
    for f in fids.values():
        if (f.get("role") or "output") != "input" and f["id"] in filled and f["id"] not in listed and field_object(f) in objs_with_dest:
            p.append(f"R3: field {f['id']} is filled but no destination on {field_object(f)} lists it; add it to that destination's fields[]")
    # R4 files, R6 cycles, R7 ai + picklist
    if base:
        for pid, pl in pls.items():
            if pl.get("values_from") and not os.path.exists(os.path.join(base, pl["values_from"])): p.append(f"R4: picklist {pid}: values_from file {pl['values_from']} is not next to the playbook")
        for lk_id, lk in lks.items():
            if lk.get("rows_from") and not os.path.exists(os.path.join(base, lk["rows_from"])): p.append(f"lookup {lk_id}: rows_from file {lk['rows_from']} is not next to the playbook")
    for pid, pl in pls.items():
        if not isinstance(pl, dict): p.append(f"picklist {pid}: must be an object with label and values"); continue
        if not pl.get("values") and not pl.get("values_from"): p.append(f"picklist {pid}: needs values[] or values_from")
    graph = {f["id"]: set((f.get("needs") or []) + ([f["inherits"]] if f.get("inherits") else [])) for f in fids.values()}
    state = {}
    def cyc(x, trail):
        if state.get(x) == 1: return trail + [x]
        if state.get(x) == 2: return None
        state[x] = 1
        for y in graph.get(x, ()):
            r = cyc(y, trail + [x]) if y in graph else None
            if r: return r
        state[x] = 2; return None
    for fid in graph:
        r = cyc(fid, [])
        if r: p.append(f"R6: needs/inherits loop: {' -> '.join(r)}"); break
    pick_fields = {f["id"] for f in fids.values() if f.get("type") in ("picklist", "multi_picklist")}
    mf = method_fills(m, ids, fids)
    for n in ids.values():
        if n.get("type") != "method" or n.get("kind") != "ai": continue
        mine = mf.get(n["id"], set())
        if mine & pick_fields and not n.get("picklist"):
            p.append(f"R7: ai method {n['id']} fills a picklist field ({', '.join(sorted(mine & pick_fields))}) but carries no picklist: <id>, so the compiler cannot constrain the answer")
    return p


def validate(m, base=None):
    p = []
    adapter = load_adapter(m.get("platform") or "databar")
    superseded = {}
    if adapter:
        for w in adapter.get("waterfalls", []):
            for eid in w.get("instead_of", []): superseded[eid] = w["identifier"]
    for k in ("spec", "title", "goal", "nodes", "edges"):
        if k not in m: p.append(f"missing top-level field: {k}")
    if p: return p
    if not str(m["spec"]).startswith(("playbook/", "system/")): p.append(f"unknown spec: {m['spec']}")
    if m.get("status") and m["status"] not in STATUSES: p.append(f"status must be one of {sorted(STATUSES)}")
    if not m.get("summary"): p.append("summary: add one sentence on what this playbook is, said to the reader (the first tab shows it under the name)")
    elif len(m["summary"]) > 120: p.append(f"summary over 120 characters ({len(m['summary'])}): one sentence")
    scaffold = str(m.get("id", "")).startswith("_")  # the template and the parts file carry stand-ins on purpose
    if not scaffold:
        for where, s in placeholder_hits(m): p.append(f"placeholder: {where} still reads the stand-in sentence (\"{s}\"); write the real one")
    ids = {}
    for n in m["nodes"]:
        nid = n.get("id")
        if not nid or not n.get("type") or not n.get("label"): p.append(f"node missing id/type/label: {n}"); continue
        if nid in ids: p.append(f"duplicate node id: {nid}")
        ids[nid] = n
        if n["type"] not in NODE_TYPES: p.append(f"{nid}: unknown type {n['type']}")
        if n["type"] == "method" and n.get("kind") not in METHOD_KINDS: p.append(f"{nid}: method needs kind in {sorted(METHOD_KINDS)}")
        if n["type"] == "signal" and not n.get("answer"): p.append(f"{nid}: signal should say what a good answer looks like")
        if n["type"] == "decision" and not n.get("branches"): p.append(f"{nid}: decision needs branches[]")
        if n.get("shape") and n["shape"] not in SHAPES: p.append(f"{nid}: shape must be one of {sorted(SHAPES)}")
        if n["type"] != "note" and len(n["label"]) > 90: p.append(f"{nid}: label over 90 characters")
        if n.get("card") and n["card"] != "titled": p.append(f"{nid}: card must be \"titled\" or left out")
        if n.get("card") == "titled" and not (n.get("plain") or n.get("detail")): p.append(f"{nid}: a titled card needs a plain sentence or detail to show under the title")
        if n.get("card") == "titled" and len(n["label"]) > 60: p.append(f"{nid}: a titled card's label is its title; keep it under 60 characters")
        a = n.get("attach")
        if a and (not a.get("provider") or not a.get("ref")): p.append(f"{nid}: attach needs provider and ref")
        if a and a.get("provider") == "databar" and str(a.get("ref", "")).startswith("enrichment:"):
            try: eid = int(str(a["ref"]).split(":")[1])
            except ValueError: eid = None
            if eid in superseded and not a.get("instead_of_waterfall"): p.append(f"adapter: {nid} attaches enrichment {eid} but waterfall '{superseded[eid]}' covers this job; attach the waterfall, or say why not in attach.instead_of_waterfall")
    for e in m["edges"]:
        if e.get("from") not in ids: p.append(f"edge from unknown node: {e.get('from')}")
        if e.get("to") not in ids: p.append(f"edge to unknown node: {e.get('to')}")
        if e.get("kind") not in EDGE_KINDS: p.append(f"edge {e.get('from')}->{e.get('to')}: unknown kind {e.get('kind')}")
    seen = {}
    for c in m.get("containers", []):
        if c.get("type") not in ("table", "flow", "sheet", "agent", "tool"): p.append(f"container {c.get('id')}: type must be table/flow/sheet/agent/tool")
        for nid in c.get("holds", []):
            if nid not in ids: p.append(f"container {c.get('id')} holds unknown node {nid}")
            elif nid in seen: p.append(f"node {nid} is in two containers ({seen[nid]}, {c.get('id')})")
            seen[nid] = c.get("id")
    if m.get("containers"):
        for nid, n in ids.items():
            if n["type"] in ("source", "segment", "method", "message", "decision", "destination") and nid not in seen:
                p.append(f"rule 6: {n['type']} '{n['label']}' is in no container")
    cids = {c.get("id") for c in m.get("containers", [])}
    sids, stacked = set(), {}
    for s in m.get("stacks", []) or []:
        sid = s.get("id")
        if not sid or not s.get("label"): p.append(f"stack missing id/label: {s}"); continue
        if sid in ids or sid in cids or sid in sids: p.append(f"stack id clashes with another id: {sid}")
        sids.add(sid)
        if re.search(r"\b(ways?|in order|tried|try|waterfall|fallback)\b|\d", s["label"], re.I) or len(s["label"]) > 40:
            p.append(f"stack {sid}: the label names the job only (\"Mobile number\"); the card's tag already says how many ways and that they run in order")
        holds = s.get("holds") or []
        if len(holds) < 2: p.append(f"stack {sid}: holds fewer than two cards")
        for nid in holds:
            if nid not in ids: p.append(f"stack {sid} holds unknown node {nid}")
            elif nid in stacked: p.append(f"node {nid} is in two stacks ({stacked[nid]}, {sid})")
            stacked[nid] = sid
        homes = {seen.get(nid) for nid in holds if nid in ids}
        if len(homes) > 1: p.append(f"stack {sid}: its cards sit in different containers; a stack lives inside one")
    for i, st in enumerate((m.get("storyline") or {}).get("steps", [])):
        if not st.get("title") or not st.get("focus"): p.append(f"storyline step {i+1}: needs title and focus[]")
        for f in st.get("focus", []):
            if f not in ids and f not in cids and f not in sids: p.append(f"storyline step {i+1}: unknown id {f}")
    # questions: what only the customer can decide, apart from assumptions (what we decided)
    fids = {f.get("id") for f in (m.get("fields") or []) if isinstance(f, dict)}
    qids = set()
    for i, q in enumerate(m.get("questions") or []):
        if not isinstance(q, dict) or not q.get("text"): p.append(f"questions[{i}]: needs text"); continue
        qid = q.get("id") or f"q{i+1}"
        if qid in qids: p.append(f"question {qid}: duplicate id")
        qids.add(qid)
        if q.get("status") and q["status"] not in ("open", "decided"): p.append(f"question {qid}: status is open or decided")
        if q.get("for") and q["for"] not in ("client", "team", "both"): p.append(f"question {qid}: for is client, team or both")
        for pin in q.get("pins", []) or []:
            if pin not in ids and pin not in cids and pin not in sids and pin not in fids: p.append(f"question {qid}: pins unknown id {pin} (a card, group, stack or field)")
    for nid, n in ids.items():
        if "review" in n and not isinstance(n["review"], bool): p.append(f"{nid}: review is true or false")
        if n.get("review") and n["type"] != "destination": p.append(f"{nid}: review belongs on a destination (a person looks at each row that lands there)")
        if n.get("mode") and n["mode"] not in ("create", "update", "upsert"): p.append(f"{nid}: mode is create, update or upsert")
        if n.get("mode") in ("update", "upsert") and not n.get("match_on"): p.append(f"{nid}: mode {n['mode']} needs match_on (the field the record is matched on)")
        if n.get("updates") and (n["updates"] not in ids or ids[n["updates"]]["type"] != "source"): p.append(f"{nid}: updates must name a source card")
    risky = {nid for r in m.get("risks", []) for nid in r.get("nodes", [])}
    for i, r in enumerate(m.get("risks", []) or []):
        if not isinstance(r, dict): p.append(f"risks[{i}]: must be an object with text and nodes[]"); continue
        for nid in r.get("nodes") or []:
            if nid not in ids and nid not in cids and nid not in sids: p.append(f"risks[{i}]: pinned to unknown id {nid} (a card, group or stack)")
    p += validate_registry(m, ids, base)
    # critique rules
    for nid, n in ids.items():
        if n["type"] == "signal" and not any(e.get("from") == nid and e.get("kind") == "answered_by" for e in m["edges"]):
            p.append(f"rule 1: signal '{n['label']}' has no method answering it")
        if n["type"] == "method" and n.get("kind") in ("ai", "scraper"):
            has_fb = any(e.get("from") == nid and e.get("kind") == "fallback" for e in m["edges"])
            if not has_fb and nid not in risky: p.append(f"rule 2: {n['kind']} method '{n['label']}' has no fallback and no listed risk")
        if n["type"] == "decision":
            br = [b.lower() for b in n.get("branches", [])]
            if not any(w in b for b in br for w in ("unknown", "neither", "other", "unclear", "otherwise")) and not n.get("notes"):
                p.append(f"rule 3: decision '{n['label']}' has no unknown/neither branch and no note saying why")
        if n["type"] == "destination" and not any(e.get("to") == nid for e in m["edges"]):
            p.append(f"rule 4: destination '{n['label']}' is never reached")
        if n["type"] == "segment" and not any(e.get("from") == nid and e.get("kind") in ("receives", "feeds", "asks") for e in m["edges"]):
            p.append(f"rule 7: segment '{n['label']}' receives no message and feeds nothing")
        if n["type"] == "outcome" and not any(e.get("to") == nid and e.get("kind") == "yields" for e in m["edges"]):
            p.append(f"rule 8: outcome '{n['label']}' is not yielded by any destination")
        if n["type"] in ("source", "segment", "signal", "message", "decision", "destination", "outcome") and not n.get("plain"):
            p.append(f"client: {n['type']} '{n['label']}' has no plain sentence (client mode falls back to the label)")
    return p


def leads_nowhere(m, ids):
    """rule 9: signals and methods with no arrow path to any destination, and that fill no field (fields reach destinations through the registry)."""
    dests = {nid for nid, n in ids.items() if n.get("type") == "destination"}
    if not dests or str(m.get("id", "")).startswith("_"): return []
    fids = {f["id"]: f for f in (m.get("fields") or []) if isinstance(f, dict) and f.get("id")}
    filling = set(method_fills(m, ids, fids)) | {nid for nid, n in ids.items() if n.get("fills")}
    back = {}
    for e in m.get("edges", []):
        if e.get("from") in ids and e.get("to") in ids: back.setdefault(e["to"], set()).add(e["from"])
    leads, queue = set(dests), list(dests)
    while queue:
        for prev in back.get(queue.pop(), ()):
            if prev not in leads: leads.add(prev); queue.append(prev)
    return [n for nid, n in ids.items() if n.get("type") in ("signal", "method") and nid not in leads and nid not in filling]

def _depths(m):
    """How far right each card sits: longest path from the sources over the arrows (what the layout does), loops ignored."""
    ids = [n.get("id") for n in m.get("nodes", []) if isinstance(n, dict) and n.get("id")]
    s = set(ids); fwd = {i: [] for i in ids}
    for e in m.get("edges", []):
        if e.get("from") in s and e.get("to") in s and e.get("from") != e.get("to"): fwd[e["from"]].append(e["to"])
    order, state, back = [], {}, set()
    def visit(v):
        state[v] = 1
        for w in fwd[v]:
            if state.get(w) == 1: back.add((v, w)); continue
            if w not in state: visit(w)
        state[v] = 2; order.append(v)
    for v in ids:
        if v not in state: visit(v)
    depth = {v: 0 for v in ids}
    for v in reversed(order):
        for w in fwd[v]:
            if (v, w) not in back: depth[w] = max(depth[w], depth[v] + 1)
    wired = {e.get("from") for e in m.get("edges", [])} | {e.get("to") for e in m.get("edges", [])}
    return {v: d for v, d in depth.items() if v in wired}  # a card with no arrows (a note) has no place in the order


def story_order(m):
    """Notes for a storyline that does not read left to right."""
    out = []
    steps = [st for st in ((m.get("storyline") or {}).get("steps") or []) if isinstance(st, dict)]
    if len(steps) < 2: return out
    depth = _depths(m)
    holds = {}
    for c in (m.get("containers") or []) + (m.get("stacks") or []):
        if isinstance(c, dict) and c.get("id"): holds[c["id"]] = c.get("holds") or []
    def where(st):
        ds = []
        for f in st.get("focus") or []:
            for nid in ([f] + holds.get(f, [])):
                if nid in depth: ds.append(depth[nid])
        return min(ds) if ds else None
    prev, prev_t = None, None
    for i, st in enumerate(steps):
        d = where(st)
        if d is not None and prev is not None and d < prev:
            out.append(f"storyline: step {i+1} \"{st.get('title')}\" sits left of step {i} \"{prev_t}\"; a walk reads left to right, reorder or merge")
        if d is not None: prev, prev_t = d, st.get("title")
    if len(steps) > 8: out.append(f"storyline: {len(steps)} steps; five to eight read well")
    return out


_MECH_TITLE = ["source", "stack", "waterfall", "method", "enrichment", "flow", "table", "pipeline", "provider", "api", "fallback", "in order", "lookup", "node", "container"]
_MECH_TEXT = ["waterfall", "stack", "enrichment", "pipeline", "provider", "api", "fallback", "flow", "node", "container", "in order"]
def story_words(m):
    """Notes for a storyline step that names the drawing's mechanics instead of what happens to the client's rows."""
    out = []
    steps = [st for st in ((m.get("storyline") or {}).get("steps") or []) if isinstance(st, dict)]
    def hits(words, s):
        return [w for w in words if re.search(r"\b" + re.escape(w) + r"(s|es)?\b", s or "", re.I)]
    for i, st in enumerate(steps):
        found = hits(_MECH_TITLE, st.get("title")) + [w for w in hits(_MECH_TEXT, st.get("text")) if w not in hits(_MECH_TITLE, st.get("title"))]
        if found:
            out.append(f"storyline: step {i+1} \"{st.get('title')}\" names the mechanics ({', '.join(found)}); a step says what happens to the client's rows or what they get (\"Find their work email\"), the how belongs in the card's detail")
    return out


def notes(m):
    """Soft lines: worth knowing, never a failure."""
    out = []
    ids = {n.get("id"): n for n in m.get("nodes", []) if isinstance(n, dict)}
    out += unknown_keys(m)
    for i, r in enumerate(m.get("risks") or []):
        if isinstance(r, dict) and not r.get("nodes"): out.append(f"risks[{i}] is pinned to no card: name the weakest step in nodes[]")
    out += story_order(m)
    out += story_words(m)
    stray = leads_nowhere(m, ids)
    for n in stray[:6]: out.append(f"rule 9: {n.get('type')} '{n.get('label')}' leads nowhere: no arrow path from it reaches a destination; feed it into one, or drop it")
    if len(stray) > 6: out.append(f"rule 9: {len(stray) - 6} more card(s) lead nowhere")
    qs = [q for q in (m.get("questions") or []) if isinstance(q, dict) and (q.get("status") or "open") == "open"]
    if qs: out.append(f"{len(qs)} open question(s) for the customer: " + "; ".join((q.get("text") or "")[:80] for q in qs[:3]) + (" …" if len(qs) > 3 else ""))
    for nid, n in ids.items():
        if n.get("review") and not n.get("fields"): out.append(f"{nid}: a review destination usually carries a 'why it is here' field")
        if n.get("type") == "decision":
            for e in m.get("edges", []):
                if e.get("from") == nid and e.get("kind") == "routes" and re.search(r"unknown|unclear|neither", str(e.get("label", "")), re.I):
                    t = ids.get(e.get("to"))
                    if t and not (t.get("review") or t.get("kind") == "human"): out.append(f"{nid}: the {e.get('label')} branch lands in '{t.get('label')}', which is not marked review; who looks at those rows?")
    fields = [f for f in (m.get("fields") or []) if isinstance(f, dict) and f.get("id")]
    if fields:
        filled_nodes = set(method_fills(m, ids, {f["id"]: f for f in fields}))
        edges = m.get("edges", [])
        decides = {e.get("from") for e in edges if e.get("kind") == "decides"}
        idle = [n["id"] for n in ids.values() if n.get("type") == "method" and n["id"] not in filled_nodes and n["id"] not in decides]
        if idle: out.append(f"R8: {len(idle)} method(s) fill no field and feed no decision: " + ", ".join(idle[:6]))
        declared = {c.get("key") for c in (m.get("field_columns") or []) if isinstance(c, dict)}
        stray = sorted({k for f in fields for k in f if k not in FIELD_KEYS and k not in declared and not k.startswith("_")})
        if stray: out.append(f"fields carry keys that are neither built in nor in field_columns: {', '.join(stray[:6])}  (declare them as columns, or drop them)")
        noex = [f["id"] for f in fields if not f.get("example") and not f.get("options") and (f.get("role") or "output") != "input"]
        if noex: out.append(f"R8: {len(noex)} field(s) have no example: " + ", ".join(noex[:6]) + (" …" if len(noex) > 6 else ""))
        out.append(f"registry: {len(fields)} fields on {len(m.get('objects') or []) or 1} object(s), {len(m.get('picklists') or {})} picklist(s), {len(m.get('lookups') or {})} lookup(s)")
    paid = [n for n in ids.values() if n.get("type") == "method" and n.get("kind") in ("database", "ai", "scraper")]
    if paid and not any(n.get("attach") for n in ids.values()): out.append(f"not priced yet: {len(paid)} step(s) will carry the cost per row (" + ", ".join(sorted({n['kind'] for n in paid})) + ")")
    return out


if __name__ == "__main__":
    if len(sys.argv) < 2: print(__doc__); sys.exit(2)
    bad = 0
    for path in sys.argv[1:]:
        with open(path) as f: m = json.load(f)
        probs = validate(m, os.path.dirname(os.path.abspath(path)))
        print(f"{path}: {'ok' if not probs else str(len(probs)) + ' problem(s)'}")
        for x in probs: print("  -", x)
        for x in notes(m): print("  note:", x)
        bad |= bool(probs)
    sys.exit(1 if bad else 0)
