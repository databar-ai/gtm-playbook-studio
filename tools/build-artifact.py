#!/usr/bin/env python3
"""Bundle the viewer and one or more playbooks into a single HTML file that needs no server.

    python3 tools/build-artifact.py out.html playbooks/a.json [playbooks/b.json ...] [--mode client|engineer] [--logo path.svg] [--brand "Your company"] [--title "Set name"] [--description "What this set is"] [--brand-json brand.json]

The old order (playbook first, then out.html) still works for one playbook. With several
playbooks the page shows a tab per playbook. --mode sets the view the file opens in
(default engineer; use client for a stakeholder). --logo embeds an image for the header slot
(any playbook's own `logo` wins over it); --brand is the alt text. --title and --description name
the whole set in the header. --brand-json embeds a brand file (logo, name, mode, theme,
theme_dark, credit) so the file carries the palette.
"""
import json, sys, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
import base64, mimetypes
def opt(name):
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else None
mode = opt("--mode") or "engineer"
logo_path, brand_name = opt("--logo"), opt("--brand")
col_title, col_desc, brand_json = opt("--title"), opt("--description"), opt("--brand-json")
skip = {sys.argv.index(n) + 1 for n in ("--mode", "--logo", "--brand", "--title", "--description", "--brand-json") if n in sys.argv}
args = [a for i, a in enumerate(sys.argv) if i > 0 and i not in skip and not a.startswith("--")]
outs = [a for a in args if a.endswith(".html")]; srcs = [a for a in args if not a.endswith(".html")]
if len(outs) != 1 or not srcs: print(__doc__); sys.exit(2)
out = outs[0]
pbs = [json.load(open(s)) for s in srcs]
html = (root / "index.html").read_text()
payload = pbs[0] if len(pbs) == 1 else pbs
blob = json.dumps(payload, ensure_ascii=False).replace("</script", "<\\/script")
html = html.replace("/*__EMBED__*/null", blob, 1).replace("/*__MODE__*/'engineer'", repr(mode), 1)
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
if col_title or col_desc: html = html.replace("/*__COLLECTION__*/null", json.dumps({"title": col_title, "description": col_desc}), 1)
pathlib.Path(out).write_text(html)
print(f"wrote {out} ({len(html)} bytes) with {len(pbs)} playbook(s): " + ", ".join(p.get("title", "?") for p in pbs) + f"; opens in {mode} view")
