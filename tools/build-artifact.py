#!/usr/bin/env python3
"""Bundle the viewer and one or more playbooks into a single HTML file that needs no server.

    python3 tools/build-artifact.py out.html playbooks/a.json [playbooks/b.json ...] [--mode client|engineer]

The old order (playbook first, then out.html) still works for one playbook. With several
playbooks the page shows a tab per playbook. --mode sets the view the file opens in
(default engineer; use client for a stakeholder).
"""
import json, sys, pathlib
root = pathlib.Path(__file__).resolve().parent.parent
mode = sys.argv[sys.argv.index("--mode") + 1] if "--mode" in sys.argv else "engineer"
skip = {sys.argv.index("--mode") + 1} if "--mode" in sys.argv else set()
args = [a for i, a in enumerate(sys.argv) if i > 0 and i not in skip and not a.startswith("--")]
outs = [a for a in args if a.endswith(".html")]; srcs = [a for a in args if not a.endswith(".html")]
if len(outs) != 1 or not srcs: print(__doc__); sys.exit(2)
out = outs[0]
pbs = [json.load(open(s)) for s in srcs]
html = (root / "index.html").read_text()
payload = pbs[0] if len(pbs) == 1 else pbs
blob = json.dumps(payload, ensure_ascii=False).replace("</script", "<\\/script")
html = html.replace("/*__EMBED__*/null", blob, 1).replace("/*__MODE__*/'engineer'", repr(mode), 1)
pathlib.Path(out).write_text(html)
print(f"wrote {out} ({len(html)} bytes) with {len(pbs)} playbook(s): " + ", ".join(p.get("title", "?") for p in pbs) + f"; opens in {mode} view")
