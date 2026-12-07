#!/usr/bin/env python3
"""Validate a playbook file against the spec and the critique rules. Standard library only.

    python3 tools/validate.py playbooks/local-service-fleet-qualification.json
Exit code 0 = clean, 1 = problems (listed one per line).
"""
import json, re, sys, os

NODE_TYPES = {"source", "segment", "signal", "method", "message", "decision", "destination", "outcome", "note"}
EDGE_KINDS = {"asks", "splits", "receives", "answered_by", "then", "fallback", "fan_out", "decides", "routes", "feeds", "yields"}
METHOD_KINDS = {"database", "scraper", "ai", "formula", "human"}
SHAPES = {"rect", "round", "diamond"}
STATUSES = {"draft", "in_review", "approved", "building", "live"}

def load_adapter(platform):
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "adapters", f"{platform}.json")
    try:
        with open(path) as f: return json.load(f)
    except Exception: return None

def validate(m):
    p = []
    adapter = load_adapter(m.get("platform") or "databar")
    superseded = {}
    if adapter:
        for w in adapter.get("waterfalls", []):
            for eid in w.get("instead_of", []): superseded[eid] = w["identifier"]
    for k in ("spec", "title", "goal", "nodes", "edges"):
        if k not in m: p.append(f"missing top-level field: {k}")
    if p: return p
    if not str(m["spec"]).startswith(("playbook/", "system-map/")): p.append(f"unknown spec: {m['spec']}")
    if m.get("status") and m["status"] not in STATUSES: p.append(f"status must be one of {sorted(STATUSES)}")
    if not m.get("summary"): p.append("summary: add one sentence on what this playbook is, said to the reader (the first tab shows it under the name)")
    elif len(m["summary"]) > 120: p.append(f"summary over 120 characters ({len(m['summary'])}): one sentence")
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
    risky = {nid for r in m.get("risks", []) for nid in r.get("nodes", [])}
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

if __name__ == "__main__":
    if len(sys.argv) < 2: print(__doc__); sys.exit(2)
    bad = 0
    for path in sys.argv[1:]:
        with open(path) as f: m = json.load(f)
        probs = validate(m)
        print(f"{path}: {'ok' if not probs else str(len(probs)) + ' problem(s)'}")
        for x in probs: print("  -", x)
        bad |= bool(probs)
    sys.exit(1 if bad else 0)
