#!/usr/bin/env python3
"""Print a playbook (or every playbook of a system) as indented text in reading order. Standard library only.

    python3 tools/outline.py playbooks/<id>.json
    python3 tools/outline.py systems/<id>/system.json

An agent reads this in seconds where a 460 KB page needs a browser: the source, each question with the
ways of answering it, forks with their branches, where rows land, what the client gets, then the fields,
lists, questions and risks. Steps the arrows never reach are listed last, so a dangling card shows up.
"""
import json, sys, pathlib

ORDER = ["source", "segment", "signal", "method", "message", "decision", "destination", "outcome", "note"]


def load(path):
    return json.load(open(path))


def books(path):
    d = load(path); p = pathlib.Path(path)
    if str(d.get("spec", "")).startswith("system/"):
        out = []
        for ref in d.get("playbooks", []):
            f = p.parent / (ref if isinstance(ref, str) else ref["file"])
            out.append(load(f))
        return d, out
    return None, [d]


def one(g):
    g = (g or "record").strip()
    if g == "people": return "person"
    return g[:-3] + "y" if g.endswith("ies") else (g[:-1] if g.endswith("s") else g)


def outline(pb):
    L = []
    by = {n["id"]: n for n in pb.get("nodes", [])}
    edges = pb.get("edges", [])
    outs = {}
    for e in edges: outs.setdefault(e.get("from"), []).append(e)
    stack_of = {nid: s for s in (pb.get("stacks") or []) for nid in s.get("holds", [])}
    cont_of = {nid: c for c in (pb.get("containers") or []) for nid in c.get("holds", [])}
    fills_of = {}  # node id -> field ids it produces (filled_by, signal fills, and the methods answering those signals)
    for f in pb.get("fields", []) or []:
        fb = f.get("filled_by"); fb = fb if isinstance(fb, list) else ([fb] if fb else [])
        for nid in fb: fills_of.setdefault(nid, []).append(f["id"])
    for n in pb.get("nodes", []):
        for fid in n.get("fills", []) or []: fills_of.setdefault(n["id"], []).append(fid)
    for s in pb.get("nodes", []):  # the methods answering a signal (and their fallbacks) produce what the signal fills
        if s.get("type") != "signal" or not s.get("fills"): continue
        queue = [e.get("to") for e in edges if e.get("from") == s["id"] and e.get("kind") == "answered_by"]; seen = set()
        while queue:
            nid = queue.pop(0)
            if nid in seen: continue
            seen.add(nid)
            for fid in s["fills"]:
                if fid not in fills_of.setdefault(nid, []): fills_of[nid].append(fid)
            queue += [e.get("to") for e in edges if e.get("from") == nid and e.get("kind") == "fallback"]
    for k, lk in (pb.get("lookups") or {}).items():
        if isinstance(lk, dict) and lk.get("to"):
            for n in pb.get("nodes", []):
                if n.get("lookup") == k and lk["to"] not in fills_of.setdefault(n["id"], []): fills_of[n["id"]].append(lk["to"])
    filled_by = {}  # field id -> node ids that produce it
    for nid, fids in fills_of.items():
        for fid in fids: filled_by.setdefault(fid, []).append(nid)

    L.append(f"{pb.get('title', '?')}  [{pb.get('id', '?')}]  status: {pb.get('status', 'draft')}" + (f"  platform: {pb['platform']}" if pb.get("platform") else ""))
    if pb.get("summary"): L.append(f"  summary: {pb['summary']}")
    if pb.get("goal"): L.append(f"  goal: {pb['goal']}")
    if pb.get("rows"): L.append(f"  rows: {pb['rows'].get('count')} {pb['rows'].get('unit', '')}".rstrip())
    if pb.get("scope"): L.append(f"  scope: {json.dumps(pb['scope'], ensure_ascii=False)}")

    seen = set()

    def tag(n):
        t = n["type"] + (f"/{n['kind']}" if n.get("kind") else "")
        extra = []
        if n.get("attach"): extra.append(f"{n['attach'].get('cost_per_row', '?')} {n['attach'].get('unit', 'cr')}/row")
        if n.get("review"): extra.append("review")
        if n.get("mode"): extra.append(n["mode"] + (f" on {n['match_on']}" if n.get("match_on") else ""))
        if fills_of.get(n["id"]): extra.append(f"fills {len(fills_of[n['id']])} field(s)")
        return f"[{t}{' · ' + ', '.join(extra) if extra else ''}]"

    def line(depth, n, via=None):
        pre = "  " * depth + ("- " if depth else "")
        s = f"{pre}{via + ' ' if via else ''}{n['id']}  {tag(n)}  {n.get('label', '')}"
        if n["id"] in stack_of and n["type"] == "method": s += f"   (in stack {stack_of[n['id']]['id']})"
        L.append(s)
        if n["type"] == "signal" and (n.get("answer") or n.get("example")):
            L.append("  " * depth + f"    answer: {n.get('answer', '')}" + (f"   e.g. {n['example']}" if n.get("example") else ""))
        if n["type"] == "decision" and n.get("branches"): L.append("  " * depth + f"    branches: {', '.join(n['branches'])}")
        if n["type"] in ("source", "destination") and n.get("fields"):
            names = [f if isinstance(f, str) else (f.get("label") or f.get("id")) for f in n["fields"]]
            L.append("  " * depth + f"    fields: {', '.join(names)}")
        if fills_of.get(n["id"]): L.append("  " * depth + f"    fills: {', '.join(fills_of[n['id']])}")
        if n.get("sequence"): L.append("  " * depth + f"    touches: {' → '.join(n['sequence'])}")

    def walk(nid, depth, via=None, limit=None):
        n = by.get(nid)
        if not n: L.append("  " * depth + f"- {via or ''} {nid}  [missing card]"); return
        if nid in seen: L.append("  " * depth + f"- {via + ' ' if via else ''}→ {nid} (above)"); return
        seen.add(nid); line(depth, n, via)
        kinds = {"asks": 1, "splits": 2, "receives": 3, "answered_by": 4, "then": 5, "fallback": 6, "fan_out": 7, "decides": 8, "routes": 9, "feeds": 10, "yields": 11}
        for e in sorted(outs.get(nid, []), key=lambda e: kinds.get(e.get("kind"), 99)):
            if limit is not None and cont_of.get(e["to"]) is not None and cont_of.get(e["to"]) is not limit and by.get(e["to"], {}).get("type") not in ("destination", "outcome"):
                L.append("  " * (depth + 1) + f"- {e['kind']}{' (' + e['label'] + ')' if e.get('label') else ''} → {e['to']} (in {cont_of[e['to']]['label']})"); continue
            walk(e["to"], depth + 1, e["kind"] + (f" ({e['label']})" if e.get("label") else ""), limit)

    conts = pb.get("containers") or []
    if conts:
        for c in conts:
            held = [by[i] for i in c.get("holds", []) if i in by]
            L.append(""); L.append(f"[{c['type']}] {c.get('label', c['id'])}  ({c['id']})" + (f" · one row = one {one(c['grain'])}" if c.get("grain") else "") + (f" · runs: {c['trigger']}" if c.get("trigger") else "") + (f" · ref {c['ref']}" if c.get("ref") else ""))
            if c.get("plain"): L.append(f"  {c['plain']}")
            starts = [n for n in held if n["type"] == "source"] or [n for n in held if not any(e.get("to") == n["id"] for e in edges)]
            for n in sorted(starts, key=lambda n: ORDER.index(n["type"]) if n["type"] in ORDER else 99): walk(n["id"], 1, None, c)
            for n in sorted(held, key=lambda n: ORDER.index(n["type"]) if n["type"] in ORDER else 99):
                if n["id"] not in seen: walk(n["id"], 1, None, c)
    else:
        L.append("")
        for n in [n for n in pb.get("nodes", []) if n["type"] == "source"]: walk(n["id"], 1)
    rest = [n for n in pb.get("nodes", []) if n["id"] not in seen and n["type"] != "note"]
    if rest:
        L.append(""); L.append("Not reached from any source (check the arrows):")
        for n in rest: walk(n["id"], 1)
    notes = [n for n in pb.get("nodes", []) if n["type"] == "note" and n["id"] not in seen]
    if notes: L.append(""); L.append("Notes: " + " | ".join(n.get("label", "") for n in notes))
    for s in pb.get("stacks") or []: L.append(f"Stack {s['id']} \"{s.get('label', '')}\": {', '.join(s.get('holds', []))}")

    objs = pb.get("objects") or []; fields = pb.get("fields") or []
    if objs or fields:
        L.append(""); L.append(f"Fields: {len(fields)} on {len(objs) or 1} object(s)")
        for o in objs or [{"id": None}]:
            fs = [f for f in fields if (f.get("object") or (f["id"].split(".")[0] if "." in f["id"] else None)) == o["id"]] if o["id"] else fields
            if o["id"]: L.append(f"  {o['id']}" + (f" ({o.get('label')})" if o.get("label") else "") + (f" · {o['system']}" if o.get("system") else "") + (f" · key {o['key']}" if o.get("key") else "") + (f" · parent {o['parent']}" if o.get("parent") else ""))
            for f in fs:
                fb = ", ".join(filled_by.get(f["id"], []))
                bits = [f.get("type", "text")]
                if f.get("options"): bits.append(f"list {f['options']}")
                if f.get("role") and f["role"] != "output": bits.append(f["role"])
                if f.get("write"): bits.append(f"write {f['write']}")
                if f.get("when"): w = f["when"]; bits.append("when " + w.get("field", "?") + (" blank" if w.get("blank") else (" in " + "/".join(w.get("in", [])) if w.get("in") else (" not in " + "/".join(w.get("not_in", [])) if w.get("not_in") else ""))))
                if f.get("inherits"): bits.append(f"inherits {f['inherits']}")
                if f.get("needs"): bits.append("needs " + ", ".join(f["needs"]))
                L.append(f"    {f['id']}  {f.get('label', '')}  [{' · '.join(bits)}]" + (f"  ← {fb}" if fb else f"  ← inherits {f['inherits']}" if f.get("inherits") else "  ← (nothing fills this yet)" if (f.get("role") or "output") != "input" and (f.get("write") or "if_blank") != "never" else "") + (f"  e.g. {f['example']}" if f.get("example") else ""))
    pl = pb.get("picklists") or {}
    if pl:
        L.append(""); L.append("Lists:")
        for k, v in pl.items():
            vals = v.get("values") or []
            L.append(f"  {k}" + (f" ({v.get('label')})" if v.get("label") else "") + f": {len(vals) or v.get('count', 0)} values" + (f" from {v['values_from']}" if v.get("values_from") else "") + (f"; unknown → {v['unknown']}" if v.get("unknown") else "") + (": " + ", ".join(x.get("value", "") if isinstance(x, dict) else str(x) for x in vals[:8]) + (" …" if len(vals) > 8 else "") if vals else ""))
    lk = pb.get("lookups") or {}
    if lk:
        L.append("Lookups:")
        for k, v in lk.items(): L.append(f"  {k}: {v.get('from')} → {v.get('to')}" + (f" from {v['rows_from']}" if v.get("rows_from") else "") + (f", default {v['default']}" if v.get("default") else ""))
    if pb.get("parameters"): L.append(""); L.append("Set before running: " + "; ".join(f"{p.get('label', p['id'])}" + (f" (e.g. {p['example']})" if p.get("example") else "") for p in pb["parameters"]))
    qs = pb.get("questions") or []
    if qs:
        L.append(""); L.append(f"Questions ({sum(1 for q in qs if (q.get('status') or 'open') == 'open')} open):")
        for q in qs: L.append(f"  [{q.get('status') or 'open'}] {q.get('id', '')}: {q.get('text', '')}" + (f"  default: {q['default']}" if q.get("default") else "") + (f"  pins: {', '.join(q['pins'])}" if q.get("pins") else "") + (f"  for: {q['for']}" if q.get("for") else ""))
    if pb.get("assumptions"): L.append(""); L.append("Assumptions: " + " | ".join(pb["assumptions"]))
    if pb.get("risks"): L.append("Risks: " + " | ".join(f"{r.get('text', '')} ({', '.join(r.get('nodes', []))})" for r in pb["risks"]))
    return "\n".join(L) + "\n"


if __name__ == "__main__":
    if len(sys.argv) < 2: print(__doc__); sys.exit(2)
    for path in sys.argv[1:]:
        sysd, pbs = books(path)
        if sysd: print(f"System: {sysd.get('title', sysd.get('id'))}  ({len(pbs)} playbooks)\n")
        for pb in pbs: print(outline(pb))
