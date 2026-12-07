#!/usr/bin/env python3
"""Compile a playbook bound to Databar into a build plan.

    python3 tools/compile-databar.py playbooks/<id>.json            # writes build/<id>.databar.json + .md
    python3 tools/compile-databar.py playbooks/<id>.json --write-back build/<id>.refs.json

The plan is a file, not an action. It lists, per `table` container, the columns,
enrichments, waterfalls and exporters to create, and per `flow` container a flow
config in Databar's own schema (enrichment / waterfall / condition / table_add_row /
output nodes). A person or the /playbook skill applies it through the Databar MCP
(create_table, create_column, add_table_enrichment, add_table_waterfall,
create_flow, validate_flow_config, estimate_flow_cost) and then runs --write-back
with the ids Databar returned, which fills containers[].ref in the playbook.

Reference syntax in attach.inputs: {field} = source column or playbook parameter,
{node_id.port} = another step's output, anything else = literal, mixed = template.
Standard library only.
"""
import json, re, sys, pathlib

TOKEN = re.compile(r"\{\??([a-zA-Z0-9_]+)(?:\.([a-zA-Z0-9_.]+))?\}")

def load(path):
    return json.load(open(path))

def refs_in(value):
    return [(m.group(1), m.group(2)) for m in TOKEN.finditer(value or "")]

def binding(slot, value, fn_inputs, node_ids):
    """One Databar input binding for a flow node."""
    toks = refs_in(value)
    whole = TOKEN.fullmatch(value.strip()) if value else None
    if not toks:
        return {"id": slot, "from": "static", "value": value}
    if whole:
        name, port = whole.group(1), whole.group(2)
        if name in node_ids and port:
            return {"id": slot, "from": "node", "node_id": name, "ref": port}
        fn_inputs.add(name)
        return {"id": slot, "from": "function", "ref": name}
    refs = []
    for name, port in toks:
        if name in node_ids and port:
            refs.append({"id": f"{name}.{port}", "from": "node", "node_id": name, "ref": port})
        else:
            fn_inputs.add(name); refs.append({"id": name, "from": "function", "ref": name})
    # dedupe refs by id
    seen, uniq = set(), []
    for r in refs:
        if r["id"] not in seen: seen.add(r["id"]); uniq.append(r)
    return {"id": slot, "from": "static_with_refs", "template": value, "refs": uniq}

def attach_ref(n):
    a = n.get("attach") or {}
    kind, _, ident = (a.get("ref") or "").partition(":")
    return a, kind, ident

def compile_table(pb, c, by):
    held = [by[i] for i in c.get("holds", []) if i in by]
    src = next((n for n in held if n["type"] == "source"), None)
    columns, steps, exporters = [], [], []
    for f in (src or {}).get("fields", []):
        columns.append({"name": f.get("label") or f["id"], "key": f["id"], "type": "text", "from": "input", "example": f.get("example")})
    for n in held:
        if n["type"] != "method": continue
        a, kind, ident = attach_ref(n)
        step = {"node": n["id"], "label": n["label"], "column": n["label"], "inputs": a.get("inputs", {}), "cost_per_row": a.get("cost_per_row")}
        if kind == "enrichment": step.update({"action": "add_table_enrichment", "enrichment_id": int(ident)})
        elif kind == "waterfall": step.update({"action": "add_table_waterfall", "waterfall_identifier": ident})
        elif kind == "feature" and ident == "formula": step.update({"action": "create_column", "column_type": "formula", "expression": a.get("inputs", {}).get("expression", "")})
        else: step.update({"action": "manual", "note": f"no Databar attachment on {n['id']}; attach one or do this step by hand"})
        steps.append(step)
    for n in held:
        if n["type"] == "destination":
            exporters.append({"node": n["id"], "label": n["label"], "action": "add_table_exporter or export_table", "note": n.get("detail", "")})
    signals = [n for n in held if n["type"] == "signal"]
    if not signals and not columns:
        for d in held:
            if d["type"] == "destination":
                for f in d.get("fields", []) or []:
                    columns.append({"name": f.get("label") or f["id"], "key": f["id"], "type": "text", "from": "flow", "example": f.get("example")})
    for s in signals:
        columns.append({"name": s["label"], "key": s["id"], "type": "text", "from": "signal", "example": s.get("example")})
        columns.append({"name": f"{s['label']} · source", "key": s["id"] + "_source", "type": "link", "from": "signal_source"})
    return {"container": c["id"], "name": c["label"], "grain": c.get("grain"), "trigger": c.get("trigger"),
            "ref": c.get("ref"), "columns": columns, "steps": steps, "exporters": exporters}

def compile_flow(pb, c, by):
    held = [by[i] for i in c.get("holds", []) if i in by]
    ids = {n["id"] for n in pb["nodes"]}
    fn_inputs, nodes = set(), []
    edges = pb["edges"]
    methods = [n for n in held if n["type"] == "method"]
    # which ports of which node are referenced anywhere in this flow
    wanted = {}
    for n in methods:
        for v in ((n.get("attach") or {}).get("inputs") or {}).values():
            for name, port in refs_in(v):
                if name in ids and port: wanted.setdefault(name, set()).add(port)
    unresolved = []
    def ports_for(n):
        out = [{"id": "result"}]
        declared = (n.get("attach") or {}).get("outputs") or {}
        for port in sorted(wanted.get(n["id"], ())):
            rf = declared.get(port)
            if isinstance(rf, int): out.append({"id": port, "response_field_id": rf})
            else: out.append({"id": port}); unresolved.append(f"{n['id']}.{port}: no response_field_id in attach.outputs; port binds the whole response")
        return out
    for n in methods:
        a, kind, ident = attach_ref(n)
        inputs = [binding(k, v, fn_inputs, ids) for k, v in (a.get("inputs") or {}).items()]
        base = {"id": n["id"], "label": n["label"], "on_error": "skip", "on_no_data": "skip"}
        if kind == "enrichment":
            nodes.append({**base, "type": "enrichment", "data": {"enrichment_id": int(ident), "inputs": inputs, "outputs": ports_for(n)}})
        elif kind == "waterfall":
            nodes.append({**base, "type": "waterfall", "data": {"waterfall_identifier": ident, "enrichments": [], "inputs": inputs, "outputs": ports_for(n)}})
        elif kind == "feature" and ident == "formula":
            nodes.append({"id": n["id"], "label": n["label"], "type": "jq", "on_error": "skip", "data": {"expression": "# TODO translate: " + (a.get("inputs") or {}).get("expression", ""), "inputs": inputs, "outputs": [{"id": "result"}]}})
        else:
            nodes.append({"id": n["id"], "label": n["label"] + " (no attachment: pick an enrichment)", "type": "enrichment", "on_error": "skip", "on_no_data": "skip", "data": {"enrichment_id": 0, "inputs": [], "outputs": [{"id": "result"}]}})
    # fallbacks: run B only when A came back empty
    for e in edges:
        if e["kind"] == "fallback" and e["from"] in {n["id"] for n in methods} and e["to"] in ids:
            nodes.append({"id": f"if_empty_{e['from']}", "type": "condition", "label": f"{by[e['from']]['label']} found nothing?", "on_error": "skip",
                          "data": {"inputs": [{"id": "prev", "from": "node", "node_id": e["from"], "ref": "result"}],
                                   "formula": '{{prev}} == "" || {{prev}} == "[]" || {{prev}} == "null"', "then_nodes": [e["to"]], "else_nodes": []}})
    # decisions → condition with rules; routes → table_add_row into the destination's table
    for d in [n for n in held if n["type"] == "decision"]:
        feeder = next((e["from"] for e in edges if e["to"] == d["id"] and e["kind"] == "decides"), None)
        routes = [e for e in edges if e["from"] == d["id"] and e["kind"] == "routes"]
        rules, writes, by_dest = [], {}, {}
        for r in routes: by_dest.setdefault(r["to"], []).append(r.get("label") or "yes")
        for to, labels in by_dest.items():
            dest = by.get(to); dest_c = next((cc for cc in pb.get("containers", []) if to in cc.get("holds", [])), None)
            wid = f"write_{to}"
            writes[wid] = {"id": wid, "type": "table_add_row", "label": f"Add row to {dest_c['label'] if dest_c else (dest or {}).get('label', to)}", "on_error": "skip",
                           "data": {"table": (dest_c or {}).get("ref") or "", "inputs": [], "outputs": [{"id": "row_id"}, {"id": "created"}],
                                    "_resolve": "bind inputs by column UUID after the destination table exists; see plan.tables[].columns"}}
            rules.append({"id": re.sub(r"[^a-z0-9]+", "_", " or ".join(labels).lower()).strip("_") or "rule", "label": " or ".join(labels),
                          "formula": " || ".join(f'{{{{tier}}}} == "{l}"' for l in labels), "nodes": [wid]})
        cond = {"id": d["id"], "type": "condition", "label": d["label"], "on_error": "skip",
                "data": {"inputs": [{"id": "tier", "from": "node", "node_id": feeder or "", "ref": "result"}], "rules": rules, "otherwise_nodes": []}}
        nodes.append(cond); nodes.extend(writes.values())
    # output: the signals this flow answers
    sigs = [n for n in held if n["type"] == "signal"]
    output_fields = [{"key": re.sub(r"[^a-z0-9_]+", "_", s["id"]), "type": "text", "description": s.get("answer", "")} for s in sigs]
    if methods:
        last = methods[-1]["id"]
        nodes.append({"id": "out", "type": "output", "label": "Result", "data": {"inputs": [{"id": f["key"], "from": "node", "node_id": last, "ref": "result"} for f in output_fields]}})
    inputs = [{"id": i, "type": "text", "required": True, "description": param_desc(pb, i)} for i in sorted(fn_inputs)]
    return {"container": c["id"], "name": c["label"], "grain": c.get("grain"), "trigger": c.get("trigger"), "ref": c.get("ref"),
            "config": {"inputs": inputs, "nodes": nodes, "output_fields": output_fields}, "unresolved_ports": unresolved,
            "apply_with": ["validate_flow_config", "estimate_flow_cost", "create_flow", "add_table_flow (attach to the source table, bind inputs to its columns)"]}

def param_desc(pb, pid):
    for p in pb.get("parameters", []):
        if p["id"] == pid: return p.get("label", "") + (f" (e.g. {p['example']})" if p.get("example") else "")
    for n in pb["nodes"]:
        for f in n.get("fields", []) or []:
            if f["id"] == pid: return f.get("label", "") + (f" (e.g. {f['example']})" if f.get("example") else "")
    return ""

def estimate(pb):
    per = sum((n.get("attach") or {}).get("cost_per_row") or 0 for n in pb["nodes"])
    rows = (pb.get("rows") or {}).get("count")
    return {"credits_per_row": per, "rows": rows, "total_credits": per * rows if rows else None, "usd_at_1c": round(per * rows / 100, 2) if rows else None}

def compile_pb(pb):
    if pb.get("platform") not in (None, "databar"):
        raise SystemExit(f"playbook is bound to {pb.get('platform')}, not databar")
    by = {n["id"]: n for n in pb["nodes"]}
    tables = [compile_table(pb, c, by) for c in pb.get("containers", []) if c["type"] == "table"]
    flows = [compile_flow(pb, c, by) for c in pb.get("containers", []) if c["type"] == "flow"]
    other = [c for c in pb.get("containers", []) if c["type"] not in ("table", "flow")]
    steps = []
    for t in tables: steps.append(f"create_table '{t['name']}' → create {len(t['columns'])} columns → {len(t['steps'])} enrichment/waterfall/formula columns → {len(t['exporters'])} exporters")
    for f in flows: steps.append(f"validate_flow_config '{f['name']}' → estimate_flow_cost → create_flow → attach to its source table → test on 3 rows")
    steps.append("write the returned ids into build/<id>.refs.json as {container_id: 'table:<uuid>' | 'flow:<id>'} and run --write-back")
    return {"playbook": pb.get("id"), "title": pb.get("title"), "platform": "databar", "parameters": pb.get("parameters", []),
            "estimate": estimate(pb), "tables": tables, "flows": flows, "other_containers": other, "apply_in_order": steps,
            "not_compiled": ["sources (attach a dataset or upload CSV by hand)", "formula expressions (written in prose; translate)", "column UUID bindings for table_add_row (after tables exist)"]}

def one(grain):
    g = (grain or "record").strip()
    if g == "people": return "person"
    return g[:-3] + "y" if g.endswith("ies") else (g[:-1] if g.endswith("s") else g)

def to_md(plan):
    L = [f"# Build plan: {plan['title']}", "", f"Estimated {plan['estimate']['credits_per_row']} credits per row" + (f", about {plan['estimate']['total_credits']} for {plan['estimate']['rows']} rows (${plan['estimate']['usd_at_1c']})" if plan['estimate'].get('rows') else ""), ""]
    if plan["parameters"]:
        L += ["## Set before running", ""] + [f"- **{p['label']}** (e.g. {p.get('example','')})" for p in plan["parameters"]] + [""]
    for t in plan["tables"]:
        L += [f"## Table: {t['name']}", f"one row = one {one(t.get('grain'))} · runs: {t.get('trigger') or 'manual'}" + (f" · deployed as {t['ref']}" if t.get('ref') else ""), "", "| column | from | example |", "|---|---|---|"]
        L += [f"| {c['name']} | {c['from']} | {c.get('example') or ''} |" for c in t["columns"]]
        L += ["", "Steps:"] + [f"{i+1}. **{s['label']}** → {s['action']}" + (f" {s.get('enrichment_id') or s.get('waterfall_identifier') or ''}" ) + (f" · {s['cost_per_row']} cr/row" if s.get('cost_per_row') is not None else "") + (("  \n   inputs: " + ", ".join(f"`{k}` = `{v}`" for k, v in s['inputs'].items())) if s.get('inputs') else "") for i, s in enumerate(t["steps"])]
        if t["exporters"]: L += ["", "Sends to:"] + [f"- {x['label']}" for x in t["exporters"]]
        L.append("")
    for f in plan["flows"]:
        cfg = f["config"]
        L += [f"## Flow: {f['name']}", f"one record = one {one(f.get('grain'))} · runs: {f.get('trigger') or 'manual'}", "",
              "Inputs: " + ", ".join(f"`{i['id']}`" for i in cfg["inputs"]), "", "Nodes:"]
        L += [f"- `{n['id']}` {n['type']}: {n.get('label','')}" for n in cfg["nodes"]]
        L += ["", "Returns: " + ", ".join(f"`{o['key']}`" for o in cfg["output_fields"]), "", "Apply with: " + " → ".join(f["apply_with"]), ""]
    L += ["## Apply in order", ""] + [f"{i+1}. {s}" for i, s in enumerate(plan["apply_in_order"])] + ["", "## Not compiled (do by hand)", ""] + [f"- {x}" for x in plan["not_compiled"]]
    return "\n".join(L) + "\n"

def write_back(pb_path, refs_path):
    pb = load(pb_path); refs = load(refs_path); n = 0
    for c in pb.get("containers", []):
        if c["id"] not in refs: continue
        r = refs[c["id"]]
        if isinstance(r, dict):
            if r.get("ref"): c["ref"] = r["ref"]
            if r.get("url"): c["url"] = r["url"]
        else: c["ref"] = r
        n += 1
    if n and pb.get("status") in (None, "draft", "in_review", "approved"): pb["status"] = "building"
    json.dump(pb, open(pb_path, "w"), indent=2, ensure_ascii=False); open(pb_path, "a").write("\n")
    print(f"wrote {n} ref(s) into {pb_path}; status={pb.get('status')}")

if __name__ == "__main__":
    if len(sys.argv) < 2: print(__doc__); sys.exit(2)
    pb_path = sys.argv[1]
    if "--write-back" in sys.argv:
        write_back(pb_path, sys.argv[sys.argv.index("--write-back") + 1]); sys.exit(0)
    pb = load(pb_path); plan = compile_pb(pb)
    out = pathlib.Path("build"); out.mkdir(exist_ok=True)
    base = out / f"{pb.get('id') or pathlib.Path(pb_path).stem}.databar"
    json.dump(plan, open(f"{base}.json", "w"), indent=2, ensure_ascii=False)
    open(f"{base}.md", "w").write(to_md(plan))
    e = plan["estimate"]
    print(f"wrote {base}.json and {base}.md: {len(plan['tables'])} table(s), {len(plan['flows'])} flow(s), {e['credits_per_row']} credits/row" + (f", ~{e['total_credits']} total" if e.get('total_credits') else ""))
