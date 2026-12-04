#!/usr/bin/env python3
"""pb: the playbook-master helper. Standard library only.

  pb new <id> [--dir <folder>] [--title "..."]     copy the template to <folder>/playbooks/<id>.json (default: ./playbooks)
  pb init-customer <name> [--root <folder>]       make <root>/<name>/{system.json, playbooks/, build/, README.md} (default root: ./playbooks)
  pb validate <file.json> [...]                    spec + critique rules; exit 1 on problems
  pb build <system.json | playbook.json> [--engineer] [--out <file.html>]
                                                   bundle the viewer; default out: build/<id>.html next to the input;
                                                   stamps whether Databar is connected here and writes databar-status.json beside it
  pb pull <page.html | playbook.json> [--into <folder or playbook.json>]
                                                   copy edits made in a saved page (or a downloaded JSON) back into the playbook files
  pb status [<project>]                            print the Databar connection status as JSON
  pb patterns                                      list the patterns (several parts drawn at once)
  pb pattern <name> <playbook.json> --id <prefix> [--set key=value ...] [--into <group id>]
                                                   drop a pattern into a playbook with consistent ids
  pb client-copy <playbook.json> [--out <file>] [--deny <words.txt>]
                                                   strip attach, parameters, notes, cost text; report words a client must not see
  pb check-client <file.json> [--deny <words.txt>] only the word check
  pb doctor [<project>]                            check python, tools, skill link, MCP entry, template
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
    print(f"wrote {dest}\nnext: fill goal, client, nodes, edges; then ./pb validate {dest}")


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
            "logo": None, "status": "draft", "playbooks": []}, indent=2) + "\n")
    readme = d / "README.md"
    if not readme.exists():
        readme.write_text(f"# {name}\n\nCustomer playbooks. `system.json` lists the playbooks shown as tabs; `playbooks/` holds them; "
                          f"`build/` holds the built pages and run notes.\n\nBuild: `pb build system.json` from the playbook-master clone.\n"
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
TEXT_KEYS = ("title", "goal", "label", "plain", "detail", "answer", "example", "client", "palette", "brief")


def cmd_pull(args):
    if not args: die("pb pull <page.html | playbook.json> [--into <folder or playbook.json>]")
    into = opt(args, "--into")
    src = pathlib.Path(args[0])
    text = src.read_text()
    if src.suffix.lower() in (".html", ".htm"):
        m = EMBED_RE.search(text)
        if not m: die("no embedded playbook found in that page (it was built before saving existed, or it is not a playbook page)")
        data = json.loads(m.group(1))
    else:
        data = json.loads(text)
    pbs = data if isinstance(data, list) else [data]
    dest = pathlib.Path(into) if into else pathlib.Path(".")
    for pb in pbs:
        pid = pb.get("id") or "playbook"
        if dest.suffix == ".json" and len(pbs) == 1: target = dest
        elif (dest / "playbooks").is_dir(): target = dest / "playbooks" / f"{pid}.json"
        else: target = dest / f"{pid}.json"
        before = json.load(open(target)) if target.exists() else None
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(json.dumps(pb, indent=2, ensure_ascii=False) + "\n")
        if before is None: print(f"wrote {target} (new)"); continue
        changes = []
        for k in ("title", "goal", "palette"):
            if before.get(k) != pb.get(k): changes.append(k)
        if before.get("client") != pb.get("client"): changes.append("client")
        bn = {n["id"]: n for n in before.get("nodes", [])}
        for n in pb.get("nodes", []):
            o = bn.get(n["id"])
            if o is None: changes.append(f"+{n['id']}"); continue
            for k in ("label", "plain", "detail", "answer", "example"):
                if o.get(k) != n.get(k): changes.append(f"{n['id']}.{k}")
        bc = {c["id"]: c for c in before.get("containers", [])}
        for c in pb.get("containers", []):
            o = bc.get(c["id"])
            if o:
                for k in ("label", "plain", "detail"):
                    if o.get(k) != c.get(k): changes.append(f"{c['id']}.{k}")
        print(f"wrote {target}: " + (f"{len(changes)} change(s): " + ", ".join(changes[:12]) + (" …" if len(changes) > 12 else "") if changes else "no text changes"))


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
    pb.pop("parameters", None); pb.pop("assumptions", None); pb.pop("approver", None); pb.pop("owner", None)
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
    for st in (pb.get("storyline") or {}).get("steps", []):
        st["focus"] = [f for f in st.get("focus", []) if f in ids or f in {c.get("id") for c in pb.get("containers", [])}]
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
    print("playbook-master doctor")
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


CMDS = {"new": cmd_new, "init-customer": cmd_init_customer, "validate": cmd_validate, "build": cmd_build,
        "client-copy": cmd_client_copy, "check-client": cmd_check_client, "doctor": cmd_doctor, "pull": cmd_pull, "status": cmd_status,
        "patterns": cmd_patterns, "pattern": cmd_pattern}

if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] in ("-h", "--help", "help"): print(__doc__); sys.exit(0)
    fn = CMDS.get(sys.argv[1])
    if not fn: die(f"unknown command {sys.argv[1]}\n{__doc__}")
    fn(sys.argv[2:])
