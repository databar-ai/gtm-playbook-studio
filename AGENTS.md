# GTM Playbook Studio, for agents

This repo is a format, a viewer and a CLI for drawing a go-to-market data system before it is built: one JSON file per playbook says where rows come from, what we find out about each row, how, what we decide, where results land and what the client gets. `./pb` validates and builds, `index.html` draws, the two skills write playbooks from a brief or a link.

## Start here

Read `QUICKSTART.md` (300 words). Do not open `SPEC.md` unless `./pb validate` prints a line you cannot fix from the template. `COMPONENTS.md` is the parts sheet; `./pb patterns` lists the shapes that come up in every playbook.

## Commands

`./pb new <id> --dir <folder> [--empty]` (lists the file in the folder's `system.json`; `--empty` for the frame only, cards from patterns) · `./pb validate <file.json> [...]` · `./pb outline <system.json|file.json>` (the playbook as indented text in reading order; read it after every change) · `./pb build <system.json|file.json>` (writes `build/<id>.html` next to it; `--engineer` for the full view; `--databar mcp|cli|none` with what your session has) · `./pb pattern <name> <file> --id <prefix>` · `./pb apply <recipe.json> <file.json>` (many patterns at once) · `./pb fields import <sheet.csv> <file.json> --object <id>` / `check` / `scaffold --into <group>` / `export` (a field list in, the registry out) · `./pb client-copy <file.json>` (`--out`, `--deny <words.txt>`) · `./pb check-client <file.json>` (the deny-word check alone) · `./pb pull <page.html> --into <folder>` (edits made in the page back into the files) · `./pb status [<project>]` (the Databar connection as JSON) · `./pb log <system.json|file.json> "what changed" --version x` · `./pb fetch <url> --out <folder>/brief` (`--stdin --name <tab>` for rows you read some other way) · `./pb doctor`.

## Skills

- `skills/playbook/SKILL.md`: brief, transcript or requirements sheet to a validated playbook and a built page.
- `skills/playbook-from-link/SKILL.md`: the same from a Google Doc, Sheet, Slides or web page.

Install into a project: `./install.sh /path/to/project` (add `--databar` for the Databar MCP entry), or `/plugin marketplace add databar-ai/gtm-playbook-studio` then `/plugin install playbook@gtm-playbook-studio` in Claude Code, or `npx skills add databar-ai/gtm-playbook-studio`.

## Rules

- Library playbooks in `playbooks/` name no customer and no vendor; customer work lives in the user's own project under `playbooks/<customer>/` (`./pb init-customer`).
- Anything shared with a client is the client copy (`./pb client-copy`): plain sentences, no provider names, no cost per step, no hit rates, no waterfall order.
- Every AI step's prompt says: facts about THIS record only, never substitute another; Unknown is a valid answer.
- Never spend credits on any platform without the user's explicit go-ahead with the cost in front of them. Never run a full list before a 3-row test.
- Keep `index.html` one file with no build step; cards inside the zoomed canvas stay flat (no transforms, clip-paths or opacity on inner boxes), see `COMPONENTS.md`.

## Databar

The format is vendor neutral; [Databar](https://databar.ai) is the first platform it compiles to. With the Databar MCP (`https://mcp.databar.ai/mcp`, OAuth sign-in, no key) or CLI (`pip install databar`, `databar login --api-key <key>`) connected, an agent can search the real sources, enrichments and waterfalls, put a cost per row on each step, test 3 rows and build the tables and flows. When neither is connected, say so in one line and offer `./install.sh <project> --databar`; never pretend to a cost you cannot read.
