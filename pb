#!/usr/bin/env python3
"""pb: the GTM Playbook Studio helper. Standard library only.

  pb new <id> [--dir <folder>] [--title "..."]     copy the template to <folder>/playbooks/<id>.json (default: ./playbooks)
  pb init-customer <name> [--root <folder>]       make <root>/<name>/{system.json, playbooks/, build/, README.md} (default root: ./playbooks)
  pb validate <file.json> [...]                    spec + critique rules; exit 1 on problems
  pb build <system.json | playbook.json> [--engineer] [--out <file.html>]
                                                   bundle the viewer; default out: build/<id>.html next to the input;
                                                   stamps whether Databar is connected here and writes databar-status.json beside it
  pb pull <page.html | playbook.json> [--into <folder or playbook.json>] [--prefer page|file]
                                                   merge the edits made in a saved page (or a downloaded JSON) into the playbook files,
                                                   field by field; a field changed on both sides is reported and kept from the file
                                                   unless --prefer page
  pb status [<project>]                            print the Databar connection status as JSON
  pb log <system.json | playbook.json> "what changed" [--version 1.2]
                                                   append a dated entry to the version log shown in the summary view
  pb patterns                                      list the patterns (several parts drawn at once)
  pb pattern <name> <playbook.json> --id <prefix> [--set key=value ...] [--into <group id>]
                                                   drop a pattern into a playbook with consistent ids
  pb client-copy <playbook.json> [--out <file>] [--deny <words.txt>]
                                                   strip attach, parameters, notes, cost text; report words a client must not see
  pb check-client <file.json> [--deny <words.txt>] only the word check
  pb doctor [<project>]                            check python, tools, skill link, MCP entry, template
  pb fetch <url> [...] [--out <folder>]           save a Google Doc (text), Sheet (one CSV per tab), Slides (text) or web page
                                                   into <folder> (default ./brief); Google files must be shared "Anyone with the link"
"""
import json, os, re, shutil, subprocess, sys, pathlib, datetime

ROOT = pathlib.Path(__file__).resolve().parent
TOOLS = ROOT / "tools"
TEMPLATE = ROOT / "playbooks" / "_template.json"
DENY_DEFAULT = ROOT / "adapters" / "client-deny.txt"


def die(msg, code=2):
    print(msg, file=sys.stderr); sys.exit(code)


def opt(args, name, default=None):
    if name in args:
        i = args.index(name); v = args[i + 1]; del args[i:i + 2]; return v
    return default


def flag(args, name):
    if name in args:
        args.remove(name); return True
    return False


def cmd_new(args):
    if not args: die("pb new <id> [--dir <folder>] [--title ...]")
    folder = pathlib.Path(opt(args, "--dir", ".")).resolve()
    title = opt(args, "--title")
    pid = args[0]
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]*", pid): die("id must be kebab-case: letters, digits, hyphens")
    dest_dir = folder / "playbooks" if folder.name != "playbooks" else folder
    dest_dir.mkdir(parents=True, exist_ok=True)
    dest = dest_dir / f"{pid}.json"
    if dest.exists(): die(f"{dest} exists; pick another id or delete it")
    pb = json.load(open(TEMPLATE))
    pb["id"] = pid
    pb["title"] = title or pid.replace("-", " ").capitalize()
    pb["tags"] = []
    dest.write_text(json.dumps(pb, indent=2, ensure_ascii=False) + "\n")
    print(f"wrote {dest}\nnext: fill goal, summary, client, nodes, edges; then ./pb validate {dest}")


def cmd_init_customer(args):
    if not args: die("pb init-customer <name> [--root <folder>]")
    root = pathlib.Path(opt(args, "--root", "playbooks")).resolve()
    name = args[0]
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]*", name): die("name must be kebab-case")
    d = root / name
    (d / "playbooks").mkdir(parents=True, exist_ok=True)
    (d / "build").mkdir(exist_ok=True)
    sysf = d / "system.json"
    if not sysf.exists():
        sysf.write_text(json.dumps({
            "spec": "system/0.1", "id": name, "title": name.replace("-", " ").title(),
            "description": "What this customer receives, one or two sentences.",
            "logo": None, "status": "draft", "playbooks": [],
            "summary": "", "references": [], "changelog": []}, indent=2) + "\n")
    readme = d / "README.md"
    if not readme.exists():
        readme.write_text(f"# {name}\n\nCustomer playbooks. `system.json` lists the playbooks shown as tabs; `playbooks/` holds them; "
                          f"`build/` holds the built pages and run notes.\n\nBuild: `pb build system.json` from the GTM Playbook Studio clone.\n"
                          f"Share only the client copy (`pb client-copy`). Keep providers, costs and mechanics out of anything the customer sees.\n")
    print(f"ready: {d}\n  system.json  (add playbooks as 'playbooks/<id>.json')\n  playbooks/   (./pb new <id> --dir {d})\n  build/       (pb build writes here)")


def run_tool(script, argv):
    return subprocess.call([sys.executable, str(TOOLS / script), *argv])


def cmd_validate(args):
    if not args: die("pb validate <file.json> [...]")
    sys.exit(run_tool("validate.py", args))


def cmd_build(args):
    if not args: die("pb build <system.json|playbook.json> [--engineer] [--out file.html]")
    mode = "engineer" if flag(args, "--engineer") else "client"
    out = opt(args, "--out")
    src = pathlib.Path(args[0]).resolve()
    if not src.exists(): die(f"not found: {src}")
    data = json.load(open(src))
    is_system = str(data.get("spec", "")).startswith("system/")
    if not out:
        base = src.parent if is_system else (src.parent.parent if src.parent.name == "playbooks" else src.parent)
        (base / "build").mkdir(exist_ok=True)
        out = base / "build" / f"{data.get('id') or src.stem}.html"
    status = databar_status(src.parent)
    stamp = {k: status[k] for k in ("connected", "via", "checked")}  # never the local project path: the page may be shared
    argv = [str(out)] + (["--system", str(src)] if is_system else [str(src)]) + ["--mode", mode, "--databar-status", json.dumps(stamp)]
    rc = run_tool("build-artifact.py", argv)
    if rc == 0:
        (pathlib.Path(out).parent / "databar-status.json").write_text(json.dumps(stamp) + "\n")
        print(f"databar: {'connected via ' + status['via'] if status['connected'] else 'not connected'} (stamped into the page)")
        print(f"open it: file://{pathlib.Path(out).resolve()}")
    sys.exit(rc)


def project_root(start):
    p = pathlib.Path(start).resolve()
    for d in [p] + list(p.parents):
        if (d / ".mcp.json").exists() or (d / ".claude").exists() or (d / ".git").exists(): return d
    return p


def databar_status(start):
    root = project_root(start)
    has = False
    mcp = root / ".mcp.json"
    if mcp.exists():
        try:
            servers = json.load(open(mcp)).get("mcpServers", {})
            has = any("databar" in k.lower() or "databar.ai" in json.dumps(v) for k, v in servers.items())
        except Exception: has = False
    cli = shutil.which("databar") is not None
    return {"connected": bool(has or cli), "via": "MCP" if has else ("CLI" if cli else None), "project": str(root),
            "checked": datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).isoformat()}


def cmd_status(args):
    print(json.dumps(databar_status(args[0] if args else "."), indent=2))


EMBED_RE = re.compile(r"const EMBEDDED = /\*__EMBED__\*/(.*?);\n\s*const DEFAULT_MODE", re.S)
SYSTEM_RE = re.compile(r"const SYSTEM = /\*__SYSTEM__\*/(\{.*?\});\s*// \{title", re.S)
SYSTEM_KEYS = ("title", "description", "summary", "references", "changelog")
TEXT_KEYS = ("title", "goal", "label", "plain", "detail", "answer", "example", "client", "palette", "brief")


def get_path(pb, path):
    parts = path.split(".")
    if parts[0] in ("nodes", "containers") and len(parts) == 3:
        item = next((x for x in pb.get(parts[0], []) if x.get("id") == parts[1]), None)
        return (item.get(parts[2]) if item else None), item is not None
    cur = pb
    for k in parts:
        if not isinstance(cur, dict) or k not in cur: return None, True
        cur = cur[k]
    return cur, True


def set_path(pb, path, value):
    parts = path.split(".")
    if parts[0] in ("nodes", "containers") and len(parts) == 3:
        item = next((x for x in pb.get(parts[0], []) if x.get("id") == parts[1]), None)
        if item is None: return False
        if value in (None, "", []): item.pop(parts[2], None)
        else: item[parts[2]] = value
        return True
    cur = pb
    for k in parts[:-1]:
        cur = cur.setdefault(k, {})
    if value in (None, "", []): cur.pop(parts[-1], None)
    else: cur[parts[-1]] = value
    return True


def same(a, b):
    return json.dumps(a, sort_keys=True) == json.dumps(b, sort_keys=True)


def merge_edits(target, pb, edits, prefer):
    """Apply the page's change list to the project file. Returns (applied, skipped, conflicts, missing)."""
    applied, skipped, conflicts, missing = [], [], [], []
    for path, ch in (edits.get("fields") or {}).items():
        cur, exists = get_path(target, path)
        if not exists: missing.append(path); continue
        src, _ = get_path(pb, path)
        want = ch.get("to") if "to" in ch else src
        if same(cur, want): skipped.append(path); continue
        if same(cur, ch.get("from")) or cur in (None, "", []):
            set_path(target, path, want); applied.append(path); continue
        if prefer == "page": set_path(target, path, want); applied.append(path + " (page won)")
        else: conflicts.append((path, cur, want))
    return applied, skipped, conflicts, missing


def cmd_pull(args):
    if not args: die("pb pull <page.html | playbook.json> [--into <folder or playbook.json>] [--prefer page|file]")
    into = opt(args, "--into"); prefer = opt(args, "--prefer", "file")
    if prefer not in ("page", "file"): die("--prefer takes page or file")
    src = pathlib.Path(args[0])
    text = src.read_text()
    sysdata = None
    if src.suffix.lower() in (".html", ".htm"):
        m = EMBED_RE.search(text)
        if not m: die("no embedded playbook found in that page (it was built before saving existed, or it is not a playbook page)")
        data = json.loads(m.group(1))
        sm = SYSTEM_RE.search(text)
        if sm:
            try: sysdata = json.loads(sm.group(1))
            except Exception: sysdata = None
    else:
        data = json.loads(text)
        if isinstance(data, dict) and "playbooks" in data and "system" in data:
            sysdata = data["system"]; data = data["playbooks"]
    pbs = data if isinstance(data, list) else [data]
    dest = pathlib.Path(into) if into else pathlib.Path(".")
    any_conflict = False
    # the system's own text (summary, references, versions) lives in system.json
    if sysdata and isinstance(sysdata, dict):
        sys_path = (dest if dest.is_dir() else dest.parent) / "system.json"
        edits = sysdata.pop("_edits", None)
        if sys_path.exists():
            target = json.load(open(sys_path))
            if edits and edits.get("fields"):
                wrapped = {"system": target}
                applied, skipped, conflicts, missing = merge_edits(wrapped, {"system": sysdata}, edits, prefer)
                target = wrapped["system"]
                # paths are system.<key>; merge_edits resolved them against {"system": ...}, so copy the result back
                sys_path.write_text(json.dumps(target, indent=2, ensure_ascii=False) + "\n")
                print(f"{sys_path}: merged {len(applied)} change(s)" + (f": {', '.join(a.replace('system.', '') for a in applied)}" if applied else ""))
                for path, cur, want in conflicts:
                    any_conflict = True
                    print(f"  CONFLICT {path}: the file says {json.dumps(cur, ensure_ascii=False)[:80]} and the page says {json.dumps(want, ensure_ascii=False)[:80]}; kept the file. Re-run with --prefer page to take the page's.")
            else:
                changed = [k for k in SYSTEM_KEYS if k in sysdata and not same(target.get(k), sysdata.get(k))]
                if changed:
                    for k in changed: target[k] = sysdata[k]
                    sys_path.write_text(json.dumps(target, indent=2, ensure_ascii=False) + "\n")
                print(f"{sys_path}: " + (f"took {', '.join(changed)} from the page" if changed else "unchanged"))
    for pb in pbs:
        pid = pb.get("id") or "playbook"
        edits = pb.pop("_edits", None)
        if dest.suffix == ".json" and len(pbs) == 1: target_path = dest
        elif (dest / "playbooks").is_dir(): target_path = dest / "playbooks" / f"{pid}.json"
        else: target_path = dest / f"{pid}.json"
        if not target_path.exists():
            target_path.parent.mkdir(parents=True, exist_ok=True)
            target_path.write_text(json.dumps(pb, indent=2, ensure_ascii=False) + "\n")
            print(f"wrote {target_path} (new file, taken whole from the page)"); continue
        target = json.load(open(target_path))
        if edits and edits.get("fields") and not edits.get("whole"):
            applied, skipped, conflicts, missing = merge_edits(target, pb, edits, prefer)
            target.pop("_edits", None)
            target_path.write_text(json.dumps(target, indent=2, ensure_ascii=False) + "\n")
            print(f"{target_path}: merged {len(applied)} change(s)" + (f": {', '.join(applied[:12])}" + (" …" if len(applied) > 12 else "") if applied else "") + (f"; {len(skipped)} already matched" if skipped else ""))
            for path in missing: print(f"  skipped {path}: that card no longer exists in the file")
            for path, cur, want in conflicts:
                any_conflict = True
                print(f"  CONFLICT {path}: the file says {json.dumps(cur, ensure_ascii=False)[:90]} and the page says {json.dumps(want, ensure_ascii=False)[:90]}; kept the file. Re-run with --prefer page to take the page's.")
        else:
            why = "the page replaced its whole playbook (Edit JSON)" if edits and edits.get("whole") else "the page carries no change list (built before merging existed)"
            before = target
            target_path.write_text(json.dumps(pb, indent=2, ensure_ascii=False) + "\n")
            changes = []
            for k in ("title", "goal", "palette", "brief", "assumptions", "risks", "client"):
                if not same(before.get(k), pb.get(k)): changes.append(k)
            bn = {n["id"]: n for n in before.get("nodes", [])}
            for n in pb.get("nodes", []):
                o = bn.get(n["id"])
                if o is None: changes.append(f"+{n['id']}"); continue
                for k in ("label", "plain", "detail", "answer", "example", "notes"):
                    if not same(o.get(k), n.get(k)): changes.append(f"{n['id']}.{k}")
            print(f"{target_path}: replaced whole file ({why}); " + (f"{len(changes)} difference(s): " + ", ".join(changes[:12]) + (" …" if len(changes) > 12 else "") if changes else "no differences"))
    if any_conflict: sys.exit(1)


def load_deny(path):
    words = []
    p = pathlib.Path(path) if path else DENY_DEFAULT
    if p.exists():
        for line in p.read_text().splitlines():
            line = line.strip()
            if line and not line.startswith("#"): words.append(line)
    return words


VISIBLE_KEYS = {"title", "label", "detail", "plain", "goal", "brief", "summary", "headline", "text", "answer", "example",
                "criteria", "description", "notes", "sequence", "branches", "assumptions"}


def visible_text(obj, key=None, out=None):
    """Only the strings a reader sees: not ids, refs or edge endpoints."""
    if out is None: out = []
    if isinstance(obj, dict):
        for k, v in obj.items(): visible_text(v, k, out)
    elif isinstance(obj, list):
        for v in obj: visible_text(v, key, out)
    elif isinstance(obj, str) and key in VISIBLE_KEYS:
        out.append(obj)
    return out


def find_leaks(obj, words):
    text = "\n".join(visible_text(obj))
    hits = []
    for w in words:
        n = len(re.findall(re.escape(w), text, flags=re.IGNORECASE))
        if n: hits.append((w, n))
    for pat, label in ((r"\b\d+(\.\d+)?\s*(credits?|cr)\b", "credit amounts"), (r"\b(enrichment|waterfall):\w+", "platform refs")):
        n = len(re.findall(pat, text, flags=re.IGNORECASE))
        if n: hits.append((label, n))
    return hits


def cmd_check_client(args):
    if not args: die("pb check-client <file.json> [--deny words.txt]")
    words = load_deny(opt(args, "--deny"))
    data = json.load(open(args[0]))
    hits = find_leaks(data, words)
    if hits:
        print(f"{args[0]}: {len(hits)} thing(s) a client should not see")
        for w, n in hits: print(f"  - {w} ({n})")
        sys.exit(1)
    print(f"{args[0]}: clean"); sys.exit(0)


MECHANIC_WORDS = ("credit", "waterfall", "cascade", "provider", "refund", "bills", "billed", "cost")


def cmd_client_copy(args):
    if not args: die("pb client-copy <playbook.json> [--out file] [--deny words.txt]")
    words = load_deny(opt(args, "--deny"))
    out = opt(args, "--out")
    src = pathlib.Path(args[0])
    pb = json.load(open(src))
    pb.pop("parameters", None); pb.pop("assumptions", None); pb.pop("approver", None); pb.pop("owner", None); pb.pop("_edits", None)
    nodes = []
    for n in pb.get("nodes", []):
        n.pop("attach", None); n.pop("providers", None); n.pop("notes", None)
        if n.get("type") == "note" and any(w in (n.get("label") or "").lower() for w in MECHANIC_WORDS):
            continue
        if n.get("plain"):
            n["detail"] = n["plain"]
        else:
            n.pop("detail", None)
        if n.get("type") in ("destination", "source") and n.get("fields"):
            n["fields"] = [f for f in n["fields"] if not any(w in (f.get("label", "") + f.get("id", "")).lower() for w in ("provider", "source", "credit", "cost", "seconds"))]
        nodes.append(n)
    pb["nodes"] = nodes
    ids = {n["id"] for n in nodes}
    pb["edges"] = [e for e in pb.get("edges", []) if e.get("from") in ids and e.get("to") in ids]
    for c in pb.get("containers", []):
        c.pop("ref", None)
        c["holds"] = [h for h in c.get("holds", []) if h in ids]
        if c.get("plain"): c["detail"] = c["plain"]
    for sk in pb.get("stacks", []) or []:
        sk["holds"] = [h for h in sk.get("holds", []) if h in ids]
        if sk.get("plain"): sk["detail"] = sk["plain"]
    if "stacks" in pb: pb["stacks"] = [sk for sk in pb["stacks"] if len(sk.get("holds", [])) >= 2]
    keep_ids = ids | {c.get("id") for c in pb.get("containers", [])} | {sk.get("id") for sk in pb.get("stacks", []) or []}
    for st in (pb.get("storyline") or {}).get("steps", []):
        st["focus"] = [f for f in st.get("focus", []) if f in keep_ids]
    pb["risks"] = [r for r in pb.get("risks", []) if not any(w in r.get("text", "").lower() for w in MECHANIC_WORDS)]
    pb.pop("platform", None)
    out = pathlib.Path(out) if out else src.with_name(src.stem + ".client.json")
    out.write_text(json.dumps(pb, indent=2, ensure_ascii=False) + "\n")
    hits = find_leaks(pb, words)
    print(f"wrote {out}")
    if hits:
        print(f"still visible to a client, fix by hand in labels/detail/brief/storyline:")
        for w, n in hits: print(f"  - {w} ({n})")
        sys.exit(1)
    print("clean: no provider names, credits or platform refs"); sys.exit(0)


def cmd_doctor(args):
    proj = pathlib.Path(args[0]).resolve() if args else None
    ok = True
    def line(label, good, hint=""):
        nonlocal ok
        ok &= good
        print(f"  {'ok     ' if good else 'missing'}  {label}" + (f"  ({hint})" if hint and not good else ""))
    print("GTM Playbook Studio doctor")
    v = sys.version_info
    line(f"python {v.major}.{v.minor}", v >= (3, 9), "needs 3.9+")
    for t in ("validate.py", "build-artifact.py", "compile-databar.py"):
        line(f"tools/{t}", (TOOLS / t).exists())
    line("index.html (viewer)", (ROOT / "index.html").exists())
    line("playbooks/_template.json", TEMPLATE.exists())
    if TEMPLATE.exists():
        rc = subprocess.call([sys.executable, str(TOOLS / "validate.py"), str(TEMPLATE)], stdout=subprocess.DEVNULL)
        line("template validates", rc == 0, "run ./pb validate playbooks/_template.json")
    if proj:
        link = proj / ".claude" / "skills" / "playbook"
        line(f"skill linked at {link}", link.exists() and (link / "SKILL.md").exists(), "run ./install.sh <project>")
        link2 = proj / ".claude" / "skills" / "playbook-from-link"
        line(f"skill linked at {link2}", link2.exists() and (link2 / "SKILL.md").exists(), "run ./install.sh <project>")
        claude_md = proj / "CLAUDE.md"
        line("CLAUDE.md mentions /playbook", claude_md.exists() and "/playbook" in claude_md.read_text(), "run ./install.sh <project>")
        mcp = proj / ".mcp.json"
        has = False
        if mcp.exists():
            try:
                servers = json.load(open(mcp)).get("mcpServers", {})
                has = any("databar" in k.lower() or "databar.ai" in json.dumps(v) for k, v in servers.items())
            except Exception: has = False
        cli = shutil.which("databar") is not None
        print(f"  {'ok     ' if has else 'optional'}  Databar MCP entry in .mcp.json" + ("" if has else f"  (add with ./install.sh {proj} --databar)"))
        print(f"  {'ok     ' if cli else 'optional'}  Databar CLI on PATH" + ("" if cli else "  (pip install databar; then databar login --api-key <key>)"))
        if not (has or cli):
            print("  without Databar: map, viewer, client copy. With it: the live catalogue of sources and enrichments with their fields in and out, cost per row, a 3-row test, a production build.")
    else:
        print("  (pass a project path to check the skill link and the optional Databar connection)")
    print("all good" if ok else "fix the lines marked missing")
    sys.exit(0 if ok else 1)


PATTERNS = ROOT / "patterns"


def load_patterns():
    out = {}
    for f in sorted(PATTERNS.glob("*.json")):
        try: out[f.stem] = json.load(open(f))
        except Exception as e: print(f"warning: {f.name}: {e}", file=sys.stderr)
    return out


def cmd_patterns(args):
    pats = load_patterns()
    if not pats: die("no patterns found in patterns/")
    for name, d in pats.items():
        print(f"{name}: {d.get('summary', '')}")
        for prm in d.get("params", []):
            dflt = d.get("defaults", {}).get(prm["id"])
            print(f"    --set {prm['id']}=...   {prm.get('label', '')}" + (f"  (default: {dflt})" if dflt is not None else "") + (f"  e.g. {prm['example']}" if prm.get("example") else ""))
        for k, v in d.get("defaults", {}).items():
            if not any(prm["id"] == k for prm in d.get("params", [])): print(f"    --set {k}=...   (default: {v})")


def fill(value, ctx):
    if isinstance(value, str):
        return re.sub(r"\{([a-zA-Z0-9_]+)\}", lambda m: str(ctx.get(m.group(1), m.group(0))), value)
    if isinstance(value, list): return [fill(v, ctx) for v in value]
    if isinstance(value, dict): return {k: fill(v, ctx) for k, v in value.items()}
    return value


def cmd_pattern(args):
    if len(args) < 2: die("pb pattern <name> <playbook.json> --id <prefix> [--set key=value ...] [--into <group id>]")
    sets = {}
    while "--set" in args:
        i = args.index("--set"); kv = args[i + 1]; del args[i:i + 2]
        if "=" not in kv: die(f"--set wants key=value, got {kv}")
        k, v = kv.split("=", 1); sets[k] = v
    prefix = opt(args, "--id"); into = opt(args, "--into")
    name, path = args[0], pathlib.Path(args[1])
    pats = load_patterns()
    if name not in pats: die(f"unknown pattern {name}; ./pb patterns lists them")
    if not prefix or not re.fullmatch(r"[a-z0-9][a-z0-9_-]*", prefix): die("--id <prefix> is required: lowercase letters, digits, - or _")
    pat = pats[name]
    ctx = dict(pat.get("defaults", {})); ctx.update(sets); ctx["id"] = prefix
    missing = [prm["id"] for prm in pat.get("params", []) if prm["id"] not in ctx]
    if missing:
        die("missing: " + ", ".join(f"--set {m}=\"...\"" for m in missing) + "\n" + "\n".join(f"  {prm['id']}: {prm.get('label','')}  e.g. {prm.get('example','')}" for prm in pat.get("params", []) if prm["id"] in missing))
    pb = json.load(open(path))
    nodes = fill(pat.get("nodes", []), ctx); edges = fill(pat.get("edges", []), ctx)
    have = {n["id"] for n in pb.get("nodes", [])}
    clash = [n["id"] for n in nodes if n["id"] in have]
    if clash: die(f"these ids already exist in {path.name}: {', '.join(clash)}; pick another --id")
    pb.setdefault("nodes", []).extend(nodes); pb.setdefault("edges", []).extend(edges)
    stks = fill(pat.get("stacks", []), ctx)
    if stks: pb.setdefault("stacks", []).extend(stks)
    known = have | {n["id"] for n in nodes}
    dangling = sorted({e[k] for e in edges for k in ("from", "to") if e[k] not in known})
    if into:
        c = next((c for c in pb.get("containers", []) if c.get("id") == into), None)
        if not c: die(f"no group with id {into} in {path.name}")
        c.setdefault("holds", []).extend([n["id"] for n in nodes if n["type"] not in ("outcome", "note")])
    path.write_text(json.dumps(pb, indent=2, ensure_ascii=False) + "\n")
    print(f"added to {path}: " + ", ".join(n["id"] for n in nodes) + (f" (into {into})" if into else ""))
    if dangling: print("these arrows point at ids that do not exist yet, add those cards or fix the --set values: " + ", ".join(dangling))
    print(f"next: ./pb validate {path}")


def cmd_log(args):
    if len(args) < 2: die("pb log <system.json | playbook.json> \"what changed\" [--version 1.2]")
    version = opt(args, "--version")
    path = pathlib.Path(args[0]); msg = " ".join(args[1:]).strip()
    d = json.load(open(path))
    entry = {"date": datetime.date.today().isoformat(), "summary": msg}
    if version: entry["version"] = version
    d.setdefault("changelog", []).append(entry)
    path.write_text(json.dumps(d, indent=2, ensure_ascii=False) + "\n")
    print(f"{path}: logged {entry['date']}" + (f" v{version}" if version else "") + f": {msg}")


# ---- fetch: a link becomes files the agent can read -------------------------------------------------------------
GDOC_RE = re.compile(r"https?://docs\.google\.com/(document|spreadsheets|presentation)/d/([A-Za-z0-9_-]+)")


def _http_get(url, accept="*/*"):
    import urllib.request, urllib.error
    req = urllib.request.Request(url, headers={"User-Agent": "gtm-playbook-studio/0.5 (pb fetch)", "Accept": accept})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return r.geturl(), r.headers.get("Content-Type", ""), r.read()
    except urllib.error.HTTPError as e:
        return e.geturl() or url, e.headers.get("Content-Type", "") if e.headers else "", b"" if e.code in (401, 403, 404) else e.read()


def _wall(final_url, ctype, body):
    if "accounts.google.com" in (final_url or ""): return True
    head = body[:400].lower()
    return b"<html" in head and (b"sign in" in body[:20000].lower() or b"accounts.google.com" in body[:20000])


def _xlsx_tabs(data):
    """All tabs of an .xlsx as {name: rows}; standard library only. Dates come back as serial numbers."""
    import zipfile, io, xml.etree.ElementTree as ET
    z = zipfile.ZipFile(io.BytesIO(data))
    ns = {"m": "http://schemas.openxmlformats.org/spreadsheetml/2006/main",
          "r": "http://schemas.openxmlformats.org/officeDocument/2006/relationships"}
    shared = []
    if "xl/sharedStrings.xml" in z.namelist():
        for si in ET.fromstring(z.read("xl/sharedStrings.xml")).findall("m:si", ns):
            shared.append("".join(t.text or "" for t in si.iter("{%s}t" % ns["m"])))
    rels = {}
    for rel in ET.fromstring(z.read("xl/_rels/workbook.xml.rels")):
        rels[rel.get("Id")] = rel.get("Target")
    out = {}
    for sh in ET.fromstring(z.read("xl/workbook.xml")).find("m:sheets", ns):
        target = rels.get(sh.get("{%s}id" % ns["r"]), "")
        path = target if target.startswith("xl/") else "xl/" + target.lstrip("/")
        if path not in z.namelist(): continue
        rows = {}
        for c in ET.fromstring(z.read(path)).iter("{%s}c" % ns["m"]):
            ref = c.get("r") or ""; col = "".join(ch for ch in ref if ch.isalpha()); rown = int("".join(ch for ch in ref if ch.isdigit()) or 0)
            ci = 0
            for ch in col: ci = ci * 26 + (ord(ch) - 64)
            t = c.get("t"); v = c.find("m:v", ns)
            if t == "s": val = shared[int(v.text)] if v is not None and v.text else ""
            elif t == "inlineStr": val = "".join(x.text or "" for x in c.iter("{%s}t" % ns["m"]))
            elif t == "b": val = "TRUE" if (v is not None and v.text == "1") else "FALSE"
            else: val = v.text if v is not None and v.text is not None else ""
            rows.setdefault(rown, {})[ci] = val
        grid = []
        for rn in sorted(rows):
            r = rows[rn]; width = max((i for i, v in r.items() if v != ""), default=0)
            grid.append([r.get(i, "") for i in range(1, width + 1)])
        width = max((len(r) for r in grid), default=0)
        grid = [r + [""] * (width - len(r)) for r in grid]
        out[sh.get("name") or f"Sheet{len(out) + 1}"] = grid
    return out


def _slug(text):
    t = re.sub(r"[^a-z0-9]+", "-", (text or "").lower()).strip("-")
    return t[:60] or "file"


def _strip_html(b):
    import html as _h
    t = b.decode("utf-8", "replace")
    t = re.sub(r"(?is)<(script|style|noscript).*?</\1>", " ", t)
    title = re.search(r"(?is)<title>(.*?)</title>", t)
    t = re.sub(r"(?i)</(p|div|li|h[1-6]|tr|br|section|article)>", "\n", t)
    t = re.sub(r"(?s)<[^>]+>", " ", t)
    t = _h.unescape(t)
    t = re.sub(r"[ \t]+", " ", t); t = re.sub(r"\n\s*\n+", "\n\n", t)
    return (title.group(1).strip() if title else ""), t.strip()


def fetch_one(url, out_dir):
    """Save one link into out_dir. Returns a list of (path, kind, preview)."""
    import csv
    out_dir.mkdir(parents=True, exist_ok=True)
    m = GDOC_RE.match(url)
    saved = []
    if m:
        kind, fid = m.group(1), m.group(2)
        if kind == "spreadsheets":
            final, ctype, body = _http_get(f"https://docs.google.com/spreadsheets/d/{fid}/export?format=xlsx")
            if not body or _wall(final, ctype, body) or not body.startswith(b"PK"):
                die(f"{url}\n  cannot read this Google Sheet: share it as \"Anyone with the link\" (Viewer), or download it as .xlsx/.csv and pass the file, or paste the rows.")
            tabs = _xlsx_tabs(body)
            base = _slug(f"sheet-{fid[:8]}")
            for name, grid in tabs.items():
                if not any(any(c for c in r) for r in grid): continue
                path = out_dir / f"{base}.{_slug(name)}.csv"
                with open(path, "w", newline="", encoding="utf-8") as f:
                    w = csv.writer(f); w.writerows(grid)
                saved.append((path, f"sheet tab \"{name}\" ({len(grid)} rows)", grid[:3]))
            if not saved: die(f"{url}\n  the sheet has no cells")
            return saved
        if kind == "document":
            final, ctype, body = _http_get(f"https://docs.google.com/document/d/{fid}/export?format=txt", "text/plain")
        else:
            final, ctype, body = _http_get(f"https://docs.google.com/presentation/d/{fid}/export/txt", "text/plain")
        if not body or _wall(final, ctype, body) or body.lstrip()[:1] == b"<":
            die(f"{url}\n  cannot read this Google file: share it as \"Anyone with the link\" (Viewer), or export it as text and pass the file, or paste it.")
        text = body.decode("utf-8-sig", "replace").replace("\r\n", "\n").strip()
        first = next((l.strip() for l in text.splitlines() if l.strip()), "")
        path = out_dir / f"{_slug(first) or kind}-{fid[:8]}.txt"
        path.write_text(text + "\n", encoding="utf-8")
        saved.append((path, "Google Doc" if kind == "document" else "Google Slides", text.splitlines()[:3]))
        return saved
    final, ctype, body = _http_get(url)
    if not body: die(f"{url}\n  nothing came back (is the page public?)")
    name = _slug(re.sub(r"^https?://", "", url))
    if "html" in ctype or body.lstrip()[:1] == b"<":
        title, text = _strip_html(body)
        path = out_dir / f"{_slug(title) or name}.txt"
        path.write_text(text + "\n", encoding="utf-8")
        saved.append((path, "web page" + (f": {title}" if title else ""), text.splitlines()[:3]))
    else:
        ext = ".csv" if "csv" in ctype else ".json" if "json" in ctype else ".txt"
        path = out_dir / f"{name}{ext}"
        path.write_bytes(body)
        saved.append((path, ctype.split(";")[0] or "file", body.decode("utf-8", "replace").splitlines()[:3]))
    return saved


def cmd_fetch(args):
    out_dir = pathlib.Path(opt(args, "--out", "brief"))
    if not args: die("usage: pb fetch <url> [...] [--out <folder>]")
    for url in args:
        for path, kind, preview in fetch_one(url, out_dir):
            print(f"saved {path}  ({kind})")
            for line in preview:
                line = ", ".join(line) if isinstance(line, list) else line
                print(f"    {line[:160]}")
    print(f"\nnext: read the saved file(s), write the brief, and add the link to system.json references as {{\"title\": ..., \"url\": \"{args[0]}\", \"note\": \"the source sheet/doc\"}}")


CMDS = {"new": cmd_new, "init-customer": cmd_init_customer, "validate": cmd_validate, "build": cmd_build,
        "client-copy": cmd_client_copy, "check-client": cmd_check_client, "doctor": cmd_doctor, "pull": cmd_pull, "status": cmd_status,
        "patterns": cmd_patterns, "pattern": cmd_pattern, "log": cmd_log, "fetch": cmd_fetch}

if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] in ("-h", "--help", "help"): print(__doc__); sys.exit(0)
    fn = CMDS.get(sys.argv[1])
    if not fn: die(f"unknown command {sys.argv[1]}\n{__doc__}")
    fn(sys.argv[2:])
