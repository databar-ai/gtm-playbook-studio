#!/usr/bin/env python3
"""Bundle the viewer and one or more playbooks into a single HTML file that needs no server.

    python3 tools/build-artifact.py out.html --system systems/<id>/system.json [--mode client|engineer] [--brand-json brand.json]
    python3 tools/build-artifact.py out.html playbooks/a.json [playbooks/b.json ...] [--title "System name"] [--description "…"] [--logo path.svg] [--brand "Your company"]

The old order (playbook first, then out.html) still works for one playbook. With several
playbooks the page shows a tab per playbook. --mode sets the view the file opens in
(default engineer; use client for a stakeholder). --logo embeds an image for the header slot
(any playbook's own `logo` wins over it); --brand is the alt text. --system bundles a whole system
(its system.json names it and lists its playbooks; one tab each). --title and --description
override the system's name in the header. --brand-json embeds a brand file (logo, name, mode,
theme, theme_dark, credit) so the file carries the palette. --databar-status '{"connected": true, "via": "MCP",
"checked": "<iso time>"}' stamps whether Databar was connected where the page was built (Settings shows it; connected null = not checked).
The page gets a <meta name="claude:search"> line from the system description or the playbook summary, for hosts that index pages.
The markers stay in the built file so the page can save a new copy of itself with edited content.
"""
import json, sys, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
import base64, mimetypes
def opt(name):
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else None
mode = opt("--mode") or "engineer"
logo_path, brand_name = opt("--logo"), opt("--brand")
col_title, col_desc, brand_json, system_path, databar_status = opt("--title"), opt("--description"), opt("--brand-json"), opt("--system"), opt("--databar-status")
skip = {sys.argv.index(n) + 1 for n in ("--mode", "--logo", "--brand", "--title", "--description", "--brand-json", "--system", "--databar-status") if n in sys.argv}
args = [a for i, a in enumerate(sys.argv) if i > 0 and i not in skip and not a.startswith("--")]
outs = [a for a in args if a.endswith(".html")]; srcs = [a for a in args if not a.endswith(".html")]
system = None
if system_path:
    sysdir = pathlib.Path(system_path).parent
    sj = json.load(open(system_path))
    srcs = [str(sysdir / (p if isinstance(p, str) else p["file"])) for p in sj.get("playbooks", [])] + srcs
    system = {"id": sj.get("id"), "title": sj.get("title"), "description": sj.get("description"), "logo": sj.get("logo"),
              "summary": sj.get("summary") or "", "references": sj.get("references") or [], "changelog": sj.get("changelog") or []}
    lp = system.get("logo")
    if lp and not str(lp).startswith(("http", "data:")):
        lp = sysdir / lp
        if lp.exists():
            mt = mimetypes.guess_type(str(lp))[0] or "image/png"
            system["logo"] = f"data:{mt};base64," + base64.b64encode(lp.read_bytes()).decode()
        else: system["logo"] = None
if len(outs) != 1 or not srcs: print(__doc__); sys.exit(2)
out = outs[0]
pbs = [json.load(open(s)) for s in srcs]
for _pb in pbs: _pb.pop("_edits", None)  # the change list belongs to a saved page, never to a fresh build
html = (root / "index.html").read_text()
payload = pbs[0] if len(pbs) == 1 else pbs
blob = json.dumps(payload, ensure_ascii=False).replace("</script", "<\\/script")
html = html.replace("/*__EMBED__*/null", "/*__EMBED__*/" + blob, 1).replace("/*__MODE__*/'engineer'", "/*__MODE__*/" + repr(mode), 1)
if databar_status: html = html.replace("/*__DATABAR__*/null", "/*__DATABAR__*/" + json.dumps(json.loads(databar_status)), 1)
brand = {}
if brand_json:
    brand = json.load(open(brand_json))
    lp = brand.get("logo")
    if lp and not lp.startswith(("http", "data:")):
        lp = pathlib.Path(brand_json).parent / lp
        if lp.exists():
            mt = mimetypes.guess_type(str(lp))[0] or "image/png"
            brand["logo"] = f"data:{mt};base64," + base64.b64encode(lp.read_bytes()).decode()
        else:
            print(f"warning: logo {lp} not found; building without a logo"); brand.pop("logo", None)
if logo_path:
    mt = mimetypes.guess_type(logo_path)[0] or "image/png"
    brand["logo"] = f"data:{mt};base64," + base64.b64encode(open(logo_path, "rb").read()).decode()
if brand_name: brand["name"] = brand_name
if brand: html = html.replace("/*__BRAND__*/null", json.dumps(brand), 1)
if col_title or col_desc: system = {**(system or {}), **({"title": col_title} if col_title else {}), **({"description": col_desc} if col_desc else {})}
if system: html = html.replace("/*__SYSTEM__*/null", "/*__SYSTEM__*/" + json.dumps(system, ensure_ascii=False).replace("</script", "<\\/script"), 1)
page_title = (system or {}).get("title") or (pbs[0].get("title") if len(pbs) == 1 else None)
def _attr(s): return str(s).replace("&", "&amp;").replace("<", "&lt;").replace('"', "&quot;")
if page_title: html = html.replace("<title>Playbook Viewer</title>", "<title>" + _attr(page_title) + "</title>", 1)
# the search line an artifact host indexes: the system's description, else the playbook's summary or goal, one sentence
search = (system or {}).get("description") or (pbs[0].get("summary") or pbs[0].get("goal") if len(pbs) == 1 else "") or ("Playbooks: " + ", ".join(p.get("title", "") for p in pbs))
search = " ".join(str(search).split())
if len(search) > 200: search = search[:197].rsplit(" ", 1)[0] + "…"
html = html.replace("</title>\n", "</title>\n<meta name=\"claude:search\" content=\"" + _attr(search) + "\">\n", 1)
pathlib.Path(out).write_text(html)
print(f"wrote {out} ({len(html)} bytes) with {len(pbs)} playbook(s): " + ", ".join(p.get("title", "?") for p in pbs) + f"; opens in {mode} view")
