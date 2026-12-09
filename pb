#!/usr/bin/env python3
"""pb: the GTM Playbook Studio helper. Standard library only.

  pb new <id> [--dir <folder>] [--title "..."] [--empty]
                                                   copy the template to <folder>/playbooks/<id>.json (default: ./playbooks); --empty
                                                   leaves out the example cards (draw with patterns instead); a system.json one level
                                                   up gets the new file listed
  pb init-customer <name> [--root <folder>]       make <root>/<name>/{system.json, playbooks/, build/, README.md} (default root: ./playbooks)
  pb validate <file.json> [...]                    spec + critique rules; exit 1 on problems
  pb build <system.json | playbook.json> [--engineer] [--out <file.html>] [--databar mcp|cli|none]
                                                   bundle the viewer; default out: build/<id>.html next to the input; writes the
                                                   search line (<meta name="claude:search">) from the title and summary; stamps the
                                                   Databar status: --databar says what the agent sees in its session (the script can
                                                   only see this project's .mcp.json and PATH, so without the flag an absent
                                                   connection is stamped "not checked", never "not connected"); prints layout facts
  pb pull <page.html | playbook.json> [--into <folder or playbook.json>] [--prefer page|file]
                                                   merge the edits made in a saved page (or a downloaded JSON) into the playbook files,
                                                   field by field; a field changed on both sides is reported and kept from the file
                                                   unless --prefer page
  pb status [<project>]                            print the Databar connection status as JSON
  pb log <system.json | playbook.json> "what changed" [--version 1.2]
                                                   append a dated entry to the version log shown in the summary view
  pb outline <system.json | playbook.json> [...]  the playbook as indented text in reading order: source, each question with its
                                                   ways, forks with branches, destinations, outcomes, then fields, lists, questions,
                                                   risks; cards no arrow reaches are listed last. Read it instead of opening the page
  pb patterns                                      list the patterns (several parts drawn at once) and the ids each one makes
  pb pattern <name> <playbook.json> --id <prefix> [--set key=value ...] [--into <group id>]
                                                   drop a pattern into a playbook with consistent ids
  pb apply <recipe.json> <playbook.json>           many patterns and raw parts in one call, checked together before anything is
                                                   written: {"patterns": [{"pattern", "id", "set": {}, "into"}], "nodes": [], "edges": [],
                                                   "stacks": [], "containers": [], "fields": [], "objects": [], "picklists": {},
                                                   "lookups": {}, "questions": [], "risks": []}
  pb client-copy <playbook.json> [--out <file>] [--deny <words.txt>]
                                                   strip attach, parameters, notes, cost text; report words a client must not see
  pb check-client <file.json> [--deny <words.txt>] the word check and the stand-in sentence check, nothing written
  pb doctor [<project>]                            check python, tools, skill link, MCP entry, template
  pb fetch <url> [...] [--out <folder>] [--fill-down <n>]
                                                   save a Google Doc (text), Sheet (one CSV per tab), Slides (text) or web page
                                                   into <folder> (default ./brief); Google files must be shared "Anyone with the link";
                                                   --fill-down n copies a blank cell in the first n columns from the row above (merged
                                                   group cells); every save is listed in <folder>/manifest.json
  pb fields import <sheet.csv> <playbook.json> [--object <id>] [--map col=key] [--dry-run]
                                                   read a field list (a CRM setup sheet) into fields[]: one row per field, header
                                                   names matched by synonym (Field / Property name, Type, Options, Example, Write rule,
                                                   Condition, Source, Notes); options cells become picklists; existing ids are never touched
  pb fields export <playbook.json> [--out f.csv]  the registry as a CSV, one row per field
  pb fields check <playbook.json>                  only the registry rules (R1-R8): what nothing fills, bad ids, picklist gaps
  pb fields scaffold <playbook.json> [--into <group>] [--kind ...] [--dry-run]
                                                   one signal and one method per output field nothing fills yet, wired from the
                                                   source into the group; placeholder words, fix them, merge signals one lookup answers
  pb fetch --stdin --name <tab or title> [--out <folder>] [--fill-down <n>]
                                                   save pasted rows or text (what you read in a browser or a connector) the same way:
                                                   tab-separated or comma-separated lines become a CSV, anything else a .txt
"""
import json, os, re, shutil, subprocess, sys, pathlib, datetime

ROOT = pathlib.Path(__file__).resolve().parent
TOOLS = ROOT / "tools"
TEMPLATE = ROOT / "playbooks" / "_template.json"
SYSTEM_DESC_PLACEHOLDER = "What this customer receives, one or two sentences."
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


def _register_in_system(dest):
    """When the new file sits in <folder>/playbooks/ and <folder>/system.json exists, list it there. Returns the system path or None."""
    sysf = dest.parent.parent / "system.json"
    if dest.parent.name != "playbooks" or not sysf.exists(): return None
    try: s = json.load(open(sysf))
    except Exception: return None
    if not str(s.get("spec", "")).startswith("system/"): return None
    rel = f"playbooks/{dest.name}"
    have = [p if isinstance(p, str) else (p or {}).get("file") for p in s.get("playbooks") or []]
    if rel not in have:
        s.setdefault("playbooks", []).append(rel)
        sysf.write_text(json.dumps(s, indent=2, ensure_ascii=False) + "\n")
    return sysf


def cmd_new(args):
    if not args: die("pb new <id> [--dir <folder>] [--title ...] [--empty]")
    empty = flag(args, "--empty")
    folder = pathlib.Path(opt(args, "--dir", ".")).resolve()
    title = opt(args, "--title")
    if not args: die("pb new <id> [--dir <folder>] [--title ...] [--empty]")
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
    if empty:
        # the frame only: the cards come from patterns (start-and-finish first, then one per question)
        pb["nodes"], pb["edges"], pb["risks"] = [], [], []
        pb["storyline"] = {"enabled": False, "steps": []}
    dest.write_text(json.dumps(pb, indent=2, ensure_ascii=False) + "\n")
    listed = _register_in_system(dest)
    nxt = (f"./pb pattern start-and-finish {dest} --id list --set ..., then one pattern per question (./pb patterns)" if empty
           else "fill goal, summary, client, nodes, edges")
    print(f"wrote {dest}" + (f"\nlisted in {listed}" if listed else "") + f"\nnext: {nxt}; then ./pb validate {dest}")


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
            "description": SYSTEM_DESC_PLACEHOLDER,
            "logo": None, "status": "draft", "playbooks": [],
            "summary": "", "references": [], "changelog": []}, indent=2) + "\n")
    readme = d / "README.md"
    if not readme.exists():
        readme.write_text(f"# {name}\n\nCustomer playbooks. `system.json` lists the playbooks shown as tabs; `playbooks/` holds them; "
                          f"`build/` holds the built pages and run notes.\n\nBuild: `pb build system.json` from the GTM Playbook Studio clone.\n"
                          f"Share only the client copy (`pb client-copy`). Keep providers, costs and mechanics out of anything the customer sees.\n")
    print(f"ready: {d}\n  system.json  (write its description; pb new lists each new playbook here)\n  playbooks/   (./pb new <id> --dir {d} --empty)\n  build/       (pb build writes here)")


def run_tool(script, argv):
    return subprocess.call([sys.executable, str(TOOLS / script), *argv])


def cmd_validate(args):
    if not args: die("pb validate <file.json> [...]")
    sys.exit(run_tool("validate.py", args))


def cmd_build(args):
    if not args: die("pb build <system.json|playbook.json> [--engineer] [--out file.html] [--databar mcp|cli|none]")
    mode = "engineer" if flag(args, "--engineer") else "client"
    out = opt(args, "--out")
    seen = opt(args, "--databar")
    if seen is not None and seen not in ("mcp", "cli", "none"): die("--databar takes mcp, cli or none: what the agent sees in its own session")
    src = pathlib.Path(args[0]).resolve()
    if not src.exists(): die(f"not found: {src}")
    data = json.load(open(src))
    is_system = str(data.get("spec", "")).startswith("system/")
    if is_system:
        books = data.get("playbooks") or []
        if not books: die(f"{src.name} lists no playbooks. Add \"playbooks/<id>.json\" to its playbooks[] (./pb new <id> --dir {src.parent} does that), then build again.")
        files = [p if isinstance(p, str) else (p or {}).get("file") or "" for p in books]
        missing = [f for f in files if not (src.parent / f).exists()]
        if missing: die(f"{src.name} lists playbooks that are not there: " + ", ".join(missing))
        if (data.get("description") or "").strip() == SYSTEM_DESC_PLACEHOLDER:
            msg = f"{src.name}: description still reads the stand-in sentence; it is the first line a client sees"
            if mode == "client": die(msg + ". Write it, or build with --engineer to preview")
            print("warning: " + msg)
    if not out:
        base = src.parent if is_system else (src.parent.parent if src.parent.name == "playbooks" else src.parent)
        (base / "build").mkdir(exist_ok=True)
        out = base / "build" / f"{data.get('id') or src.stem}.html"
    status = databar_status(src.parent)
    now = status["checked"]
    if seen is not None:
        # the agent knows its session (MCP tools present, CLI on PATH, or neither); the script cannot see user-level connections
        stamp = {"connected": seen != "none", "via": {"mcp": "MCP", "cli": "CLI"}.get(seen), "checked": now}
    elif status["connected"]:
        stamp = {"connected": True, "via": status["via"], "checked": now}
    else:
        # nothing found in this project's .mcp.json or on PATH, which proves nothing about a user-level MCP or an app connector
        stamp = {"connected": None, "via": None, "checked": now}
    argv = [str(out)] + (["--system", str(src)] if is_system else [str(src)]) + ["--mode", mode, "--databar-status", json.dumps(stamp)]
    rc = run_tool("build-artifact.py", argv)
    if rc == 0:
        (pathlib.Path(out).parent / "databar-status.json").write_text(json.dumps(stamp) + "\n")
        word = "not checked (pass --databar mcp|cli|none with what your session has)" if stamp["connected"] is None else ("connected via " + stamp["via"] if stamp["connected"] else "not connected")
        print(f"databar: {word} (stamped into the page)")
        for line in layout_facts(data, src): print("layout: " + line)
        print(f"open it: file://{pathlib.Path(out).resolve()}")
    sys.exit(rc)


def _books_of(data, src):
    if str(data.get("spec", "")).startswith("system/"):
        out = []
        for p in data.get("playbooks", []):
            f = src.parent / (p if isinstance(p, str) else p["file"])
            try: out.append(json.load(open(f)))
            except Exception: pass
        return out
    return [data]


def layout_facts(data, src):
    """Plain facts an agent can read without a browser: cards per tab, the biggest group, groups worth splitting."""
    lines = []
    for pb in _books_of(data, src):
        nodes = pb.get("nodes", []); conts = pb.get("containers", []) or []
        sizes = sorted(((len(c.get("holds", [])), c.get("label", c.get("id"))) for c in conts), reverse=True)
        big = [f"{lab} ({n} cards)" for n, lab in sizes if n > 12]
        line = f"{pb.get('title', pb.get('id'))}: {len(nodes)} cards, {len(pb.get('edges', []))} arrows, {len(conts)} groups, {len(pb.get('stacks', []) or [])} stacks"
        if sizes: line += f"; biggest group {sizes[0][1]} with {sizes[0][0]} cards"
        if big: line += "; consider splitting " + ", ".join(big)
        if pb.get("fields"): line += f"; {len(pb['fields'])} fields in the registry (Fields tab)"
        q = [x for x in pb.get("questions", []) or [] if (x.get("status") or "open") == "open"]
        if q: line += f"; {len(q)} open question(s)"
        lines.append(line)
    return lines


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


def _by_id(pb, parts):
    """nodes.<id>.<key>, containers.<id>.<key>, questions.<id>.<key>, fields.<id>.<key> (a field id may itself contain dots)."""
    if parts[0] in ("nodes", "containers", "questions", "fields", "objects") and len(parts) >= 3:
        iid = ".".join(parts[1:-1])
        return next((x for x in pb.get(parts[0], []) or [] if isinstance(x, dict) and x.get("id") == iid), None), parts[-1]
    return None, None


def get_path(pb, path):
    parts = path.split(".")
    item, key = _by_id(pb, parts)
    if key is not None:
        return (item.get(key) if item else None), item is not None
    cur = pb
    for k in parts:
        if not isinstance(cur, dict) or k not in cur: return None, True
        cur = cur[k]
    return cur, True


def set_path(pb, path, value):
    parts = path.split(".")
    item, key = _by_id(pb, parts)
    if key is not None:
        if item is None: return False
        if value in (None, "", []): item.pop(key, None)
        else: item[key] = value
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
            for k in ("title", "goal", "palette", "brief", "assumptions", "risks", "client", "questions", "fields"):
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
                "criteria", "description", "notes", "sequence", "branches", "assumptions", "default", "definition", "comment", "format"}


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
    stand_ins = _validator().placeholder_hits(data)
    if hits or stand_ins:
        print(f"{args[0]}: {len(hits) + len(stand_ins)} thing(s) a client should not see")
        for w, n in hits: print(f"  - {w} ({n})")
        for where, s in stand_ins: print(f"  - stand-in sentence at {where}: \"{s}\"")
        sys.exit(1)
    print(f"{args[0]}: clean"); sys.exit(0)


def _validator():
    """tools/validate.py as a module (shared rules: stand-in sentences, known keys)."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("pb_validate", TOOLS / "validate.py")
    mod = importlib.util.module_from_spec(spec); spec.loader.exec_module(mod); return mod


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
    # questions for the team stay inside; the client sees only what they must decide
    if pb.get("questions"): pb["questions"] = [q for q in pb["questions"] if (q.get("for") or "client") != "team"]
    # the field registry travels, minus what names a provider or a cost
    for f in pb.get("fields", []) or []:
        for k in ("source_hint", "crm_name", "status"): f.pop(k, None)
    pb.pop("lookups", None) if any("provider" in json.dumps(v).lower() for v in (pb.get("lookups") or {}).values()) else None
    pb.pop("platform", None)
    out = pathlib.Path(out) if out else src.with_name(src.stem + ".client.json")
    out.write_text(json.dumps(pb, indent=2, ensure_ascii=False) + "\n")
    hits = find_leaks(pb, words)
    stand_ins = _validator().placeholder_hits(pb)
    print(f"wrote {out}")
    if hits or stand_ins:
        print(f"still visible to a client, fix by hand in labels/detail/brief/storyline:")
        for w, n in hits: print(f"  - {w} ({n})")
        for where, s in stand_ins: print(f"  - stand-in sentence at {where}: \"{s}\"")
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
    for t in ("validate.py", "build-artifact.py", "compile-databar.py", "outline.py"):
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
        made = [x.get("id", "") for key in ("nodes", "stacks", "containers") for x in d.get(key, []) or [] if isinstance(x, dict)]
        if made: print("    makes: " + ", ".join(i.replace("{id}", "<id>") for i in made))


def fill(value, ctx):
    if isinstance(value, str):
        return re.sub(r"\{([a-zA-Z0-9_]+)\}", lambda m: str(ctx.get(m.group(1), m.group(0))), value)
    if isinstance(value, list): return [fill(v, ctx) for v in value]
    if isinstance(value, dict): return {k: fill(v, ctx) for k, v in value.items()}
    return value


PART_LISTS = ("nodes", "edges", "stacks", "fields", "objects", "questions", "risks", "containers")
PART_MAPS = ("picklists", "lookups")


def expand_pattern(pats, name, prefix, sets):
    """One pattern with its parameters filled in. Returns ({part: [...] or {...}}, [errors])."""
    errs = []
    if name not in pats: return {}, [f"unknown pattern {name}; ./pb patterns lists them"]
    if not prefix or not re.fullmatch(r"[a-z0-9][a-z0-9_-]*", prefix): return {}, [f"pattern {name}: id prefix is required: lowercase letters, digits, - or _"]
    pat = pats[name]
    ctx = dict(pat.get("defaults", {})); ctx.update(sets or {}); ctx["id"] = prefix
    missing = [prm["id"] for prm in pat.get("params", []) if prm["id"] not in ctx]
    if missing:
        errs.append(f"pattern {name} (id {prefix}) missing: " + ", ".join(f"{m}=\"...\"" for m in missing) + "\n" + "\n".join(f"    {prm['id']}: {prm.get('label','')}  e.g. {prm.get('example','')}" for prm in pat.get("params", []) if prm["id"] in missing))
        return {}, errs
    out = {k: fill(pat.get(k, []), ctx) for k in PART_LISTS if pat.get(k)}
    for k in PART_MAPS:
        if pat.get(k): out[k] = fill(pat[k], ctx)
    return out, errs


def merge_parts(pb, parts, into=None):
    """Add expanded parts to a playbook in memory. Returns (added ids, dangling edge ends, errors). Nothing is overwritten."""
    errs, added = [], []
    have = {n["id"] for n in pb.get("nodes", [])}
    new_nodes = parts.get("nodes", [])
    clash = [n["id"] for n in new_nodes if n["id"] in have]
    if clash: errs.append("these card ids already exist: " + ", ".join(clash))
    dup = [i for i in {n["id"] for n in new_nodes} if sum(1 for n in new_nodes if n["id"] == i) > 1]
    if dup: errs.append("the same card id appears twice in what is being added: " + ", ".join(sorted(dup)))
    for k in ("stacks", "containers", "objects", "fields", "questions"):
        have_k = {x.get("id") for x in (pb.get(k) or [])}
        c2 = [x.get("id") for x in parts.get(k, []) if x.get("id") in have_k]
        if c2: errs.append(f"these {k} ids already exist: " + ", ".join(map(str, c2)))
    for k in PART_MAPS:
        c3 = [i for i in (parts.get(k) or {}) if i in (pb.get(k) or {})]
        if c3: errs.append(f"these {k} already exist: " + ", ".join(c3))
    if into and not any(c.get("id") == into for c in pb.get("containers", []) + parts.get("containers", [])): errs.append(f"no group with id {into}")
    if errs: return added, [], errs
    for k in PART_LISTS:
        if parts.get(k): pb.setdefault(k, []).extend(parts[k]); added += [x.get("id") for x in parts[k] if isinstance(x, dict) and x.get("id")]
    for k in PART_MAPS:
        if parts.get(k): pb.setdefault(k, {}).update(parts[k]); added += list(parts[k].keys())
    known = have | {n["id"] for n in new_nodes}
    dangling = sorted({e[k] for e in parts.get("edges", []) for k in ("from", "to") if e.get(k) not in known})
    if into:
        c = next((c for c in pb.get("containers", []) if c.get("id") == into), None)
        c.setdefault("holds", []).extend([n["id"] for n in new_nodes if n["type"] not in ("outcome", "note")])
    return added, dangling, errs


def cmd_pattern(args):
    if len(args) < 2: die("pb pattern <name> <playbook.json> --id <prefix> [--set key=value ...] [--into <group id>]")
    sets = {}
    while "--set" in args:
        i = args.index("--set"); kv = args[i + 1]; del args[i:i + 2]
        if "=" not in kv: die(f"--set wants key=value, got {kv}")
        k, v = kv.split("=", 1); sets[k] = v
    prefix = opt(args, "--id"); into = opt(args, "--into")
    name, path = args[0], pathlib.Path(args[1])
    parts, errs = expand_pattern(load_patterns(), name, prefix, sets)
    if errs: die("\n".join(errs))
    pb = json.load(open(path))
    added, dangling, errs = merge_parts(pb, parts, into)
    if errs: die("\n".join(f"{path.name}: {e}" for e in errs) + "; pick another --id")
    path.write_text(json.dumps(pb, indent=2, ensure_ascii=False) + "\n")
    print(f"added to {path}: " + ", ".join(added) + (f" (into {into})" if into else ""))
    if dangling: print("these arrows point at ids that do not exist yet, add those cards or fix the --set values: " + ", ".join(dangling))
    print(f"next: ./pb validate {path}")


def cmd_apply(args):
    """Many patterns and raw parts from one recipe file, checked together, written once."""
    if len(args) < 2: die("pb apply <recipe.json> <playbook.json>")
    rpath, path = pathlib.Path(args[0]), pathlib.Path(args[1])
    recipe = json.load(open(rpath)); pb = json.load(open(path))
    pats = load_patterns()
    errs, steps = [], []
    # raw parts go first so a pattern's `into` can name a group the same recipe creates
    raw = {k: recipe[k] for k in PART_LISTS + PART_MAPS if recipe.get(k)}
    if raw: steps.append(("raw parts", raw, recipe.get("into")))
    for i, p in enumerate(recipe.get("patterns", []) or []):
        parts, e = expand_pattern(pats, p.get("pattern", ""), p.get("id", ""), p.get("set") or {})
        if e: errs += [f"patterns[{i}]: {x}" for x in e]; continue
        steps.append((f"{p.get('pattern')} ({p.get('id')})", parts, p.get("into")))
    if not steps and not errs: die(f"{rpath.name}: nothing to apply (no patterns, nodes, edges, fields …)")
    # dry run on a copy so one bad entry stops the whole recipe before the file changes
    trial = json.loads(json.dumps(pb)); report = []; dangling_all = set()
    for label, parts, into in steps:
        added, dangling, e = merge_parts(trial, parts, into)
        if e: errs += [f"{label}: {x}" for x in e]
        else: report.append(f"  {label}: " + ", ".join(added) + (f" (into {into})" if into else "")); dangling_all |= set(dangling)
    if errs: die(f"{rpath.name}: nothing written, fix these first:\n" + "\n".join("  " + x for x in errs))
    known = {n["id"] for n in trial.get("nodes", [])}
    dangling_all = sorted(d for d in dangling_all if d not in known)
    if dangling_all:
        die(f"{rpath.name}: nothing written: these arrows point at ids that do not exist: " + ", ".join(dangling_all)
            + "\n  add those cards to the recipe (start-and-finish makes src_list) or fix the set values that name them", 1)
    path.write_text(json.dumps(trial, indent=2, ensure_ascii=False) + "\n")
    print(f"applied {rpath.name} to {path}:\n" + "\n".join(report))
    print(f"next: ./pb validate {path} && ./pb outline {path}")


def cmd_outline(args):
    if not args: die("pb outline <system.json | playbook.json> [...]")
    sys.exit(run_tool("outline.py", args))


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
    req = urllib.request.Request(url, headers={"User-Agent": "gtm-playbook-studio/0.6 (pb fetch)", "Accept": accept})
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


def _fill_down(path, ncols):
    """Merged group cells arrive as blanks under the first row of the group: copy the value down in the first ncols columns."""
    import csv
    rows = list(csv.reader(open(path, newline="", encoding="utf-8")))
    last = {}
    for r in rows[1:]:
        for i in range(min(ncols, len(r))):
            if r[i].strip(): last[i] = r[i]
            elif i in last: r[i] = last[i]
    with open(path, "w", newline="", encoding="utf-8") as f: csv.writer(f).writerows(rows)


def _manifest_add(out_dir, path, source, kind):
    """brief/manifest.json: every file saved here, where it came from, how many rows, when. The playbook's references can cite it."""
    import csv
    mf = out_dir / "manifest.json"
    try: data = json.load(open(mf))
    except Exception: data = {"files": []}
    rows = None
    if path.suffix == ".csv":
        try: rows = max(0, sum(1 for _ in csv.reader(open(path, newline="", encoding="utf-8"))) - 1)
        except Exception: rows = None
    entry = {"file": path.name, "source": source, "kind": kind, "saved_at": datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).isoformat()}
    if rows is not None: entry["rows"] = rows
    data["files"] = [e for e in data.get("files", []) if e.get("file") != path.name] + [entry]
    data["updated"] = entry["saved_at"]
    mf.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")


def _save_stdin(out_dir, name):
    """Rows or text an agent read some other way (a browser, a Drive connector, a paste), saved in the same brief layout."""
    import csv, io
    text = sys.stdin.read().replace("\r\n", "\n").strip("\n")
    if not text.strip(): die("nothing on stdin")
    out_dir.mkdir(parents=True, exist_ok=True)
    lines = [l for l in text.split("\n") if l.strip()]
    tabs = sum(1 for l in lines if "\t" in l); commas = sum(1 for l in lines if "," in l)
    base = _slug(name)
    if tabs >= max(2, len(lines) * 0.6):
        grid = [l.split("\t") for l in text.split("\n")]
        path = out_dir / f"{base}.csv"
        with open(path, "w", newline="", encoding="utf-8") as f: csv.writer(f).writerows(grid)
        return path, f"pasted table \"{name}\" ({len(grid)} rows, tab-separated)", grid[:3]
    if name.lower().endswith(".csv") or (commas >= max(2, len(lines) * 0.8) and len({l.count(",") for l in lines[:5]}) <= 2):
        grid = list(csv.reader(io.StringIO(text)))
        path = out_dir / f"{base.replace('-csv', '')}.csv"
        with open(path, "w", newline="", encoding="utf-8") as f: csv.writer(f).writerows(grid)
        return path, f"pasted table \"{name}\" ({len(grid)} rows)", grid[:3]
    path = out_dir / f"{base}.txt"
    path.write_text(text + "\n", encoding="utf-8")
    return path, f"pasted text \"{name}\"", lines[:3]


def cmd_fetch(args):
    out_dir = pathlib.Path(opt(args, "--out", "brief"))
    fill = opt(args, "--fill-down")
    if fill is not None and not fill.isdigit(): die("--fill-down takes a number of leading columns, e.g. --fill-down 1")
    use_stdin = flag(args, "--stdin"); name = opt(args, "--name")
    if use_stdin:
        if not name: die("pb fetch --stdin needs --name <tab or title> so the file has a name")
        path, kind, preview = _save_stdin(out_dir, name)
        if fill and path.suffix == ".csv": _fill_down(path, int(fill))
        _manifest_add(out_dir, path, "pasted", kind)
        print(f"saved {path}  ({kind})")
        for line in preview: print(f"    {(', '.join(line) if isinstance(line, list) else line)[:160]}")
        print(f"listed in {out_dir / 'manifest.json'}")
        return
    if not args: die("usage: pb fetch <url> [...] [--out <folder>] [--fill-down <n>]   or   pb fetch --stdin --name <tab> [--out <folder>]")
    for url in args:
        for path, kind, preview in fetch_one(url, out_dir):
            if fill and path.suffix == ".csv": _fill_down(path, int(fill))
            _manifest_add(out_dir, path, url, kind)
            print(f"saved {path}  ({kind})")
            for line in preview:
                line = ", ".join(line) if isinstance(line, list) else line
                print(f"    {line[:160]}")
    print(f"listed in {out_dir / 'manifest.json'}")
    print(f"\nnext: read the saved file(s), write the brief, and add the link to system.json references as {{\"title\": ..., \"url\": \"{args[0]}\", \"note\": \"the source sheet/doc\"}}")



# ---- pb fields: the registry from and to a sheet ----
HEADER_KEYS = {
    "id": ("id", "field id", "key", "field key"),
    "label": ("field", "field name", "name", "label", "property", "property name", "column", "column name", "attribute"),
    "crm_name": ("internal name", "crm name", "api name", "hubspot name", "salesforce name", "internal", "slug", "internal value"),
    "object": ("object", "entity", "record", "record type", "table", "group", "section", "tab"),
    "type": ("type", "field type", "data type", "format"),
    "options": ("options", "picklist", "values", "allowed values", "list", "choices", "dropdown values", "picklist values"),
    "example": ("example", "sample", "e.g.", "example value", "sample value"),
    "role": ("role", "direction", "in/out", "input/output"),
    "write": ("write", "write rule", "overwrite", "update rule", "fill rule", "overwrite?", "rule"),
    "when": ("when", "condition", "only when", "applies when", "if"),
    "source_hint": ("source", "source hint", "where from", "data source", "provider", "how to fill", "logic", "fill logic", "how", "method", "enrichment"),
    "comment": ("comment", "comments", "notes", "note", "description", "definition", "meaning", "what it means"),
    "status": ("status",),
    "needs": ("needs", "depends on", "requires", "dependencies"),
}
TYPE_WORDS = [(r"multi.?line|long text|rich text|textarea|paragraph|free text|string", "text"), (r"multi|checkboxes|multiple", "multi_picklist"), (r"dropdown|select|picklist|enum|single.?select|list|category|radio", "picklist"), (r"bool|yes.?no|checkbox|true.?false|flag", "bool"),
              (r"currency|money|amount|revenue|\$", "currency"), (r"number|numeric|int|float|count|score|percent", "number"), (r"date|time", "date"), (r"url|link|website|domain", "url"), (r"e-?mail", "email"), (r"phone|tel", "phone")]
WRITE_WORDS_IN = [(r"never|read.?only|do not|don't|no\b", "never"), (r"append|add to|multi", "append"), (r"always|overwrite|replace|refresh", "always"), (r"blank|empty|missing|only if|fill", "if_blank")]

def _slug_(text):
    return re.sub(r"[^a-z0-9]+", "_", (text or "").lower()).strip("_")[:50] or "field"

def _norm_type(t):
    t = (t or "").strip().lower()
    if not t: return None
    if t in ("text", "number", "currency", "date", "url", "email", "phone", "picklist", "multi_picklist", "bool"): return t
    for pat, out in TYPE_WORDS:
        if re.search(pat, t): return out
    return "text"

def _norm_write(w):
    w = (w or "").strip().lower()
    if not w: return None
    if w in ("never", "if_blank", "always", "append"): return w
    for pat, out in WRITE_WORDS_IN:
        if re.search(pat, w): return out
    return None

def _split_values(s):
    parts = [p.strip().strip('"\'') for p in re.split(r"\s*(?:\n|;|\||,|\bor\b)\s*", s or "") if p.strip()]
    return [p for p in parts if p]

def _parse_when(text, labels):
    """'Lead type is Advertiser', 'if Industry in SaaS, Fintech', 'Website is blank' -> when{}; None when it cannot be read."""
    t = (text or "").strip().rstrip(".")
    if not t: return None
    m = re.match(r"(?i)^(?:if|when|only when|only if)\s+(.*)$", t); t = m.group(1) if m else t
    def fid(name):
        return labels.get(name.strip().strip('"\'').lower())
    for pat, build in [
        (r"(?i)^(.+?)\s+(?:is|=|==)\s+(?:blank|empty|missing)$", lambda m: {"field": fid(m.group(1)), "blank": True}),
        (r"(?i)^(.+?)\s+(?:is set|is filled|is present|is not blank|is not empty|!=\s*\"\"|exists)$", lambda m: {"field": fid(m.group(1)), "blank": False}),
        (r"(?i)^(.+?)\s+(?:is not|isn't|not in|!=|<>)\s+(.+)$", lambda m: {"field": fid(m.group(1)), "not_in": _split_values(m.group(2))}),
        (r"(?i)^(.+?)\s+(?:is|=|==|in|equals|is one of|one of)\s+(.+)$", lambda m: {"field": fid(m.group(1)), "in": _split_values(m.group(2))}),
    ]:
        m = re.match(pat, t)
        if m:
            w = build(m)
            if w.get("field"): return w
    return None

def _header_map(headers, overrides):
    """column name -> field key, by the HEADER_KEYS synonyms, then --map col=key overrides."""
    out, used = {}, set()
    for h in headers:
        hl = re.sub(r"\s+", " ", (h or "").strip().lower().replace("_", " "))
        for key, names in HEADER_KEYS.items():
            if key in used: continue
            if hl in names: out[h] = key; used.add(key); break
    for col, key in overrides.items():
        if key in ("filled_by", "inherits", "format", "options"): die(f"--map {col}={key}: {key} is set in the playbook, not read from a sheet column")
        if key not in HEADER_KEYS and not re.fullmatch(r"[a-z][a-z0-9_]*", key): die(f"--map {col}={key}: key must be one of {', '.join(HEADER_KEYS)}, or a lowercase name for a custom column (owner, crm_group)")
        out[col] = key
    return out

def _load_pb(path):
    try: return json.load(open(path))
    except FileNotFoundError: die(f"{path}: no such playbook")

def _save_pb(path, pb):
    pathlib.Path(path).write_text(json.dumps(pb, indent=2, ensure_ascii=False) + "\n")

def _fields_import(args):
    import csv
    dry = flag(args, "--dry-run"); obj_opt = opt(args, "--object"); overrides = {}
    while "--map" in args:
        v = opt(args, "--map"); col, _, key = v.partition("=")
        if not key: die("--map takes col=key, e.g. --map \"Property name=label\"")
        overrides[col] = key
    if len(args) < 2: die("pb fields import <sheet.csv> <playbook.json> [--object <id>] [--map col=key ...] [--dry-run]")
    csv_path, path = args[0], args[1]
    try: rows = list(csv.DictReader(open(csv_path, newline="", encoding="utf-8-sig")))
    except FileNotFoundError: die(f"{csv_path}: no such file")
    if not rows: die(f"{csv_path}: no rows under the header")
    headers = list(rows[0].keys()); hm = _header_map(headers, overrides)
    keys = set(hm.values()); custom = {k: h for h, k in hm.items() if k not in HEADER_KEYS}
    if "label" not in keys and "crm_name" not in keys and "id" not in keys:
        die(f"{csv_path}: cannot tell which column names the field. Headers: {', '.join(h for h in headers if h)}\n       pass --map \"<column>=label\"")
    pb = _load_pb(path)
    fields = pb.setdefault("fields", []); objects = pb.setdefault("objects", []); pls = pb.setdefault("picklists", {})
    if custom:
        cols = pb.setdefault("field_columns", [])
        for k, h in custom.items():
            if not any(isinstance(c, dict) and c.get("key") == k for c in cols): cols.append({"key": k, "label": h})
    have = {f.get("id") for f in fields if isinstance(f, dict)}
    added, skipped, new_pls, blank, conds_text = [], [], [], 0, []
    last_obj = None
    for r in rows:
        g = {hm[h]: (r.get(h) or "").strip() for h in headers if h in hm}
        label = g.get("label") or g.get("crm_name") or g.get("id")
        if not label: blank += 1; continue
        obj = obj_opt or g.get("object") or last_obj or "record"
        obj = _slug_(obj); last_obj = obj
        fid = g.get("id") or f"{obj}.{_slug_(g.get('crm_name') or label)}"
        if "." not in fid: fid = f"{obj}.{fid}"
        if fid in have: skipped.append(fid); continue
        f = {"id": fid, "object": obj, "label": label}
        if g.get("crm_name"): f["crm_name"] = g["crm_name"]
        t = _norm_type(g.get("type"))
        if t: f["type"] = t
        if g.get("example"): f["example"] = g["example"]
        role = (g.get("role") or "").lower()
        if role.startswith("in") or role in ("given", "source", "provided"): f["role"] = "input"
        elif role.startswith("out"): f["role"] = "output"
        elif role == "both": f["role"] = "both"
        w = _norm_write(g.get("write"))
        if w: f["write"] = w
        if w == "never" and "role" not in f: f["role"] = "input"
        if g.get("options"):
            vals = _split_values(g["options"])
            if len(vals) == 1 and vals[0] in pls: f["options"] = vals[0]
            elif vals:
                pid = _slug_(label); n = 2
                while pid in pls and pid not in new_pls: pid = f"{_slug_(label)}_{n}"; n += 1
                if pid not in pls: pls[pid] = {"label": label, "values": [{"value": v} for v in vals]}; new_pls.append(pid)
                f["options"] = pid
                if f.get("type") not in ("picklist", "multi_picklist"): f["type"] = "picklist"
            if f.get("type") in ("picklist", "multi_picklist") and "options" not in f: pass
        if g.get("source_hint"): f["source_hint"] = g["source_hint"]
        if g.get("comment"): f["comment"] = g["comment"]
        if g.get("status") and g["status"].lower() in ("planned", "attached", "tested", "live"): f["status"] = g["status"].lower()
        if g.get("when"): f["_when_text"] = g["when"]
        if g.get("needs"): f["_needs_text"] = g["needs"]
        for k in custom:
            if g.get(k): f[k] = g[k]
        fields.append(f); have.add(fid); added.append(f)
    # second pass: conditions and needs name other fields by label, which may come later in the sheet
    labels = {}
    for f in fields:
        if not isinstance(f, dict): continue
        for k in ("label", "crm_name", "id"):
            if f.get(k): labels.setdefault(str(f[k]).lower(), f["id"])
        if "." in f["id"]: labels.setdefault(f["id"].split(".", 1)[1].replace("_", " "), f["id"])
    for f in added:
        wt = f.pop("_when_text", None)
        if wt:
            w = _parse_when(wt, labels)
            if w: f["when"] = w
            else: f["comment"] = (f.get("comment", "") + (" " if f.get("comment") else "") + f"Condition: {wt}").strip(); conds_text.append(f"{f['id']}: {wt}")
        nt = f.pop("_needs_text", None)
        if nt:
            ids = [labels.get(x.lower()) for x in _split_values(nt)]
            if all(ids): f["needs"] = ids
            else: f["comment"] = (f.get("comment", "") + (" " if f.get("comment") else "") + f"Needs: {nt}").strip()
    for oid in sorted({f["object"] for f in added}):
        if not any(o.get("id") == oid for o in objects): objects.append({"id": oid, "label": oid.replace("_", " ").capitalize()})
    unmapped = [h for h in headers if h and h not in hm]
    print(f"{'would add' if dry else 'added'} {len(added)} field(s) to {path}" + (f", skipped {len(skipped)} already there" if skipped else "") + (f", {blank} row(s) with no name" if blank else ""))
    print("  columns read as: " + ", ".join(f"{h} → {k}" for h, k in hm.items()))
    if unmapped: print("  columns not used: " + ", ".join(unmapped) + "   (pass --map \"<column>=<key>\" to use one)")
    if new_pls: print("  picklists made from the options column: " + ", ".join(new_pls))
    if custom: print("  custom columns (field_columns): " + ", ".join(f"{h} → {k}" for k, h in custom.items()))
    if conds_text: print("  conditions I could not read, kept as comments:\n    " + "\n    ".join(conds_text))
    objs = sorted({f["object"] for f in added})
    if objs: print("  objects: " + ", ".join(objs))
    if dry: return
    _save_pb(path, pb)
    print(f"next: ./pb fields check {path}   then   ./pb fields scaffold {path} --into <group>   for the fields nothing fills yet")

def _fields_export(args):
    import csv, io
    out = opt(args, "--out")
    if not args: die("pb fields export <playbook.json> [--out fields.csv]")
    pb = _load_pb(args[0]); fields = [f for f in pb.get("fields") or [] if isinstance(f, dict)]
    extra = [c["key"] for c in pb.get("field_columns") or [] if isinstance(c, dict) and c.get("key")]
    cols = ["object", "id", "label", "crm_name", "type", "options", "example", "role", "write", "when", "filled_by", "needs", "inherits", "source_hint", "status", "comment"] + extra
    def when_text(w):
        if not w: return ""
        if w.get("blank") is True: return f"{w['field']} is blank"
        if w.get("blank") is False: return f"{w['field']} is set"
        if w.get("in"): return f"{w['field']} in {', '.join(map(str, w['in']))}"
        if w.get("not_in"): return f"{w['field']} not in {', '.join(map(str, w['not_in']))}"
        return w.get("field", "")
    buf = io.StringIO(); wr = csv.writer(buf); wr.writerow(cols)
    for f in fields:
        fb = f.get("filled_by"); fb = fb if isinstance(fb, list) else ([fb] if fb else [])
        wr.writerow([f.get("object") or (f["id"].split(".")[0] if "." in f["id"] else ""), f["id"], f.get("label", ""), f.get("crm_name", ""), f.get("type", ""), f.get("options", ""), f.get("example", ""),
                     f.get("role", ""), f.get("write", ""), when_text(f.get("when")), "; ".join(fb), "; ".join(f.get("needs") or []), f.get("inherits", ""), f.get("source_hint", ""), f.get("status", ""), f.get("comment", "")]
                    + ["; ".join(f[k]) if isinstance(f.get(k), list) else ("" if f.get(k) is None else str(f[k])) for k in extra])
    if out: pathlib.Path(out).write_text(buf.getvalue()); print(f"wrote {len(fields)} field(s) to {out}")
    else: sys.stdout.write(buf.getvalue())

def _fields_check(args):
    if not args: die("pb fields check <playbook.json>")
    sys.path.insert(0, str(TOOLS)); import validate as V
    pb = _load_pb(args[0]); ids = {n["id"]: n for n in pb.get("nodes", []) if isinstance(n, dict) and n.get("id")}
    probs = V.validate_registry(pb, ids, str(pathlib.Path(args[0]).resolve().parent))
    notes = [x for x in V.notes(pb) if x.startswith(("R8", "registry"))]
    fields = [f for f in pb.get("fields") or [] if isinstance(f, dict)]
    if not fields: print(f"{args[0]}: no fields[] yet"); return
    for x in probs: print("  - " + x)
    for x in notes: print("  note: " + x)
    print(f"{args[0]}: {len(fields)} field(s), {len(probs)} problem(s)")
    sys.exit(1 if probs else 0)

def _fields_scaffold(args):
    """One signal and one method per output field nothing fills yet, wired from the source into a group; the words are placeholders to fix."""
    dry = flag(args, "--dry-run"); into = opt(args, "--into"); kind_opt = opt(args, "--kind")
    if not args: die("pb fields scaffold <playbook.json> [--into <group id>] [--kind ai|database|formula|human|scraper] [--dry-run]")
    path = args[0]; pb = _load_pb(path)
    sys.path.insert(0, str(TOOLS)); import validate as V
    ids = {n["id"]: n for n in pb.get("nodes", []) if isinstance(n, dict) and n.get("id")}
    fields = [f for f in pb.get("fields") or [] if isinstance(f, dict) and f.get("id")]
    if not fields: die(f"{path}: no fields[]; run pb fields import first")
    filled = set()
    for f in fields:
        fb = f.get("filled_by"); fb = fb if isinstance(fb, list) else ([fb] if fb else [])
        if fb or f.get("inherits"): filled.add(f["id"])
    for n in ids.values():
        for fid in n.get("fills") or []: filled.add(fid)
    for lk in (pb.get("lookups") or {}).values():
        if (lk or {}).get("to"): filled.add(lk["to"])
    todo = [f for f in fields if (f.get("role") or "output") != "input" and (f.get("write") or "if_blank") != "never" and f["id"] not in filled]
    if not todo: print(f"{path}: every output field is already filled by something"); return
    cont = None
    if into:
        cont = next((c for c in pb.get("containers", []) if c.get("id") == into), None)
        if not cont: die(f"--into {into}: no group with that id (groups: {', '.join(c.get('id', '?') for c in pb.get('containers', []))})")
    src = next((n for n in pb["nodes"] if n.get("type") == "source" and (not cont or n["id"] in cont.get("holds", []))), None) or next((n for n in pb["nodes"] if n.get("type") == "source"), None)
    dests = [n for n in pb["nodes"] if n.get("type") == "destination" and (not cont or n["id"] in cont.get("holds", []))]
    def guess_kind(f):
        if kind_opt: return kind_opt
        h = " ".join([f.get("source_hint", ""), f.get("comment", "")]).lower()
        if re.search(r"\bai\b|gpt|claude|llm|classif|infer|summar|read the (web)?site|judge|assess", h): return "ai"
        if re.search(r"lookup|look up|map(ped)? from|deriv|formula|calculat|concat|copy from|same as|based on the", h): return "formula"
        if re.search(r"manual|by hand|sales rep|a person|ask the", h): return "human"
        if re.search(r"scrape|crawl|homepage|website text", h): return "scraper"
        if f.get("type") in ("picklist", "multi_picklist") and f.get("options"): return "ai"
        return "database"
    # "copy from the company" on a field that exists on another object is an inherit, not a step
    inherited = []
    for f in list(todo):
        h = " ".join([f.get("source_hint", ""), f.get("comment", "")]).lower()
        if not re.search(r"copy from|copied from|same as|inherit|from the (company|parent|account|organi[sz]ation)", h): continue
        name = f["id"].split(".", 1)[-1]
        parent = next((g for g in fields if g["id"] != f["id"] and g["id"].split(".", 1)[-1] == name and (g.get("object") or g["id"].split(".")[0]) != (f.get("object") or f["id"].split(".")[0])), None)
        if parent: f["inherits"] = parent["id"]; inherited.append(f"{f['id']} ← {parent['id']}"); todo.remove(f)
    listed = list(todo) + [f for f in fields if any(x.startswith(f["id"] + " ") for x in inherited)]  # the destination lists inherited fields too
    added_nodes, added_edges, risks = [], [], []
    for f in todo:
        base = _slug_(f["id"].split(".", 1)[-1]); sid, mid = f"s_{base}", f"m_{base}"
        n = 2
        while sid in ids or mid in ids: sid, mid = f"s_{base}_{n}", f"m_{base}_{n}"; n += 1
        label = f.get("label") or f["id"]; kind = guess_kind(f)
        sig = {"id": sid, "type": "signal", "label": f"{label}?"[:90], "answer": f.get("comment") or f"The {label.lower()} of this {f.get('object') or 'record'}.", "fills": [f["id"]], "plain": f"We find out the {label.lower()}."}
        if f.get("example"): sig["example"] = f["example"]
        how = {"ai": f"AI reads what we have and picks the {label.lower()}", "formula": f"Work out the {label.lower()} from other fields", "human": f"A person fills in the {label.lower()}", "scraper": f"Read the {label.lower()} off the website", "database": f"Look up the {label.lower()} in a data provider"}[kind]
        met = {"id": mid, "type": "method", "kind": kind, "label": how[:90], "plain": how + ".", "detail": (f"Source hint from the sheet: {f['source_hint']}\n\n" if f.get("source_hint") else "") + ("Facts about THIS record only; never substitute another. Unknown is a valid answer." if kind == "ai" else "TODO: say how.")}
        if kind == "ai" and f.get("options"): met["picklist"] = f["options"]
        added_nodes += [sig, met]; ids[sid] = sig; ids[mid] = met
        if src: added_edges.append({"from": src["id"], "to": sid, "kind": "asks"})
        added_edges.append({"from": sid, "to": mid, "kind": "answered_by"})
        for d in dests[:1]: added_edges.append({"from": mid, "to": d["id"], "kind": "feeds"})
        if kind == "ai": risks.append({"text": f"The AI may pick the wrong {label.lower()}; keep Unknown as an answer and spot-check a sample.", "nodes": [mid]})
    pb["nodes"] = pb.get("nodes", []) + added_nodes; pb["edges"] = pb.get("edges", []) + added_edges
    if risks: pb["risks"] = pb.get("risks", []) + risks
    if cont: cont["holds"] = list(dict.fromkeys(cont.get("holds", []) + [n["id"] for n in added_nodes]))
    # the one destination of the object lists the new fields, so rule 3 holds
    for d in dests[:1]:
        fl = d.get("fields") or []; have_ids = {x if isinstance(x, str) else (x or {}).get("id") for x in fl}
        d["fields"] = fl + [f["id"] for f in listed if f["id"] not in have_ids]
    print(f"{'would add' if dry else 'added'} {len(added_nodes)} card(s) and {len(added_edges)} arrow(s) for {len(todo)} unfilled field(s)" + (f" into {into}" if into else "") + (f", fed into {dests[0]['label']}" if dests else ", no destination to feed (add one)"))
    for f, i in zip(todo, range(0, len(added_nodes), 2)): print(f"  {f['id']}: {added_nodes[i]['id']} → {added_nodes[i + 1]['id']} ({added_nodes[i + 1]['kind']})")
    for x in inherited: print(f"  {x}  (inherits: copied from the parent record, no step)")
    if not src: print("  no source card: the new signals hang loose until one asks them")
    if dry: return
    _save_pb(path, pb)
    print(f"next: fix the words on each new card, merge signals one lookup answers together, then ./pb validate {path} && ./pb outline {path}")

def cmd_fields(args):
    sub = args[0] if args else ""
    fn = {"import": _fields_import, "export": _fields_export, "check": _fields_check, "scaffold": _fields_scaffold}.get(sub)
    if not fn: die("pb fields import <sheet.csv> <playbook.json> [--object <id>] [--map col=key ...] [--dry-run]\n"
                   "pb fields export <playbook.json> [--out fields.csv]\n"
                   "pb fields check <playbook.json>\n"
                   "pb fields scaffold <playbook.json> [--into <group id>] [--kind ai|database|formula|human|scraper] [--dry-run]")
    fn(args[1:])

CMDS = {"new": cmd_new, "init-customer": cmd_init_customer, "validate": cmd_validate, "build": cmd_build,
        "client-copy": cmd_client_copy, "check-client": cmd_check_client, "doctor": cmd_doctor, "pull": cmd_pull, "status": cmd_status,
        "patterns": cmd_patterns, "pattern": cmd_pattern, "apply": cmd_apply, "outline": cmd_outline, "log": cmd_log, "fetch": cmd_fetch, "fields": cmd_fields}

if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] in ("-h", "--help", "help"): print(__doc__); sys.exit(0)
    fn = CMDS.get(sys.argv[1])
    if not fn: die(f"unknown command {sys.argv[1]}\n{__doc__}")
    fn(sys.argv[2:])
