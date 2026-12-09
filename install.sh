#!/usr/bin/env bash
# Install the /playbook and /playbook-from-link skills into a Claude Code project.
#   ./install.sh /path/to/your/project             standalone: map, viewer, client copy
#   ./install.sh /path/to/your/project --databar   also adds the Databar MCP entry (cost estimates, production builds)
# Links the skill, appends one line to the project's CLAUDE.md, then runs ./pb doctor. Safe to run twice.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
PROJ=""; WITH_DATABAR=0
for a in "$@"; do
  case "$a" in --databar) WITH_DATABAR=1 ;; *) PROJ="$a" ;; esac
done
if [ -z "$PROJ" ]; then echo "usage: ./install.sh /path/to/your/project [--databar]"; exit 2; fi
PROJ="$(cd "$PROJ" && pwd)"
command -v python3 >/dev/null || { echo "python3 is required"; exit 1; }

mkdir -p "$PROJ/.claude/skills"
if [ -L "$PROJ/.claude/skills/playbook" ] || [ -e "$PROJ/.claude/skills/playbook" ]; then
  echo "skill: already present at $PROJ/.claude/skills/playbook (left as is)"
else
  ln -s "$HERE/skill" "$PROJ/.claude/skills/playbook"
  echo "skill: linked $PROJ/.claude/skills/playbook -> $HERE/skill"
fi
if [ -L "$PROJ/.claude/skills/playbook-from-link" ] || [ -e "$PROJ/.claude/skills/playbook-from-link" ]; then
  echo "skill: already present at $PROJ/.claude/skills/playbook-from-link (left as is)"
else
  ln -s "$HERE/skills/playbook-from-link" "$PROJ/.claude/skills/playbook-from-link"
  echo "skill: linked $PROJ/.claude/skills/playbook-from-link -> $HERE/skills/playbook-from-link"
fi

if [ "$WITH_DATABAR" = 1 ]; then
python3 - "$PROJ/.mcp.json" "$HERE/.mcp.json.example" <<'PY'
import json, sys, pathlib
dst, example = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
cur = json.load(open(dst)) if dst.exists() else {}
servers = cur.setdefault("mcpServers", {})
if any("databar" in k.lower() or "databar.ai" in json.dumps(v) for k, v in servers.items()):
    print("mcp: a Databar entry already exists in .mcp.json (left as is)")
else:
    servers.update(json.load(open(example))["mcpServers"])
    dst.write_text(json.dumps(cur, indent=2) + "\n")
    print(f"mcp: added 'databar' (OAuth, no key) to {dst}; the first Databar call opens a browser sign-in")
PY
else
  echo "databar: not connected (standalone install). Add it any time with: ./install.sh $PROJ --databar"
fi

CLAUDE_MD="$PROJ/CLAUDE.md"
LINE='- `/playbook <brief>` draws a data system as a shareable playbook (GTM Playbook Studio). Read its QUICKSTART.md first: `.claude/skills/playbook/../QUICKSTART.md` (the link resolves into the clone). Customer playbooks live in `playbooks/<customer>/`; share only the client copy. `/playbook-from-link <url>` does the same from a Google Doc, Sheet, Slides or web page. Works standalone; with the Databar MCP or CLI connected it can also estimate cost per row and build the system for real.'
if [ -f "$CLAUDE_MD" ] && grep -q '/playbook' "$CLAUDE_MD"; then
  echo "claude.md: already mentions /playbook (left as is)"
else
  { [ -f "$CLAUDE_MD" ] && printf '\n'; printf '## Playbooks\n%s\n' "$LINE"; } >> "$CLAUDE_MD"
  echo "claude.md: appended a Playbooks section to $CLAUDE_MD"
fi

echo
"$HERE/pb" doctor "$PROJ"
echo
echo "next: open Claude Code in $PROJ and type  /playbook <your brief>   or   /playbook-from-link <google doc or sheet url>"
