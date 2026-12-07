# playbook-master (working name)

Visual, shareable GTM playbooks. A small open format for describing a data
system before anyone builds it, an interactive viewer that draws it, and a
library of ready-made playbooks. A **playbook** is one diagram (one motion,
one JSON file); a **system** is the named set of playbooks a company or
client receives, one tab each.

People build GTM playbooks and automations with Claude all the time. There is
no way to see them. This gives a GTM engineer or a sales leader one picture
they can read, question, approve and hand to whoever builds it.

## What a playbook is

One JSON file. It answers eight questions about each row of data:

1. **Source** - where do rows come from
2. **Segments** - which rows do we treat differently (a vertical, an ICP)
3. **Signals** - what do we need to know about each row
4. **Methods** - how do we find that out (database, scraper, AI, formula, human)
5. **Messages** - what do we say to each segment, in what sequence
6. **Decisions** - what do we do with the answers
7. **Destinations** - where does the result go
8. **Outcomes** - what the client actually gets

Plus a written brief, assumptions, risks pinned to specific steps, optional
**containers** (which table or flow each step runs in, at what grain, on what
trigger), **parameters** a team sets before running, and an optional
attachment per method that says what it would cost on a given platform. The
format is vendor neutral. Databar, Clay, n8n or a spreadsheet are different
ways to *run* the same playbook. See [SPEC.md](SPEC.md).

**How-to:** [USING.md](USING.md) has one recipe per job: install, open a
playbook, build a system, add a logo, the walkthrough, plain text,
containers, attach to Databar, compile, share, methods, canvas controls.

## Quick start

```bash
git clone https://github.com/databar-ai/playbook-master.git
cd playbook-master
./install.sh /path/to/your/project            # standalone: links the skill, checks the machine
./install.sh /path/to/your/project --databar  # also connects the Databar MCP: live catalogue of data points, cost estimates, real builds
```

Then `/playbook <brief>` in that project, or `/playbook-from-link <url>` with a Google Doc, Sheet or web page shared by link. Every built page has a **Build it with Databar** button that hands you a ready prompt for the agent. The skill reads [QUICKSTART.md](QUICKSTART.md) (300 words) and copies `playbooks/_template.json`; it does not read the spec unless the validator complains. `./pb` is the helper: `new`, `init-customer`, `validate`, `build`, `client-copy`, `doctor`. [SETUP.md](SETUP.md) has the three prerequisites and how to update.

## Install (by hand)

```bash
git clone https://github.com/databar-ai/playbook-master.git
cd playbook-master
python3 -m http.server 8000      # then open http://localhost:8000
```

To write playbooks with Claude Code, link the skill into a project:

```bash
ln -s "$(pwd)/skill" /path/to/your/project/.claude/skills/playbook
```

Then `/playbook <brief>` in that project. No dependencies beyond Python 3 and
a browser; the viewer loads one small layout library from a CDN.

## See one

Open `index.html` from any static host (or `python3 -m http.server` in this
folder). It loads the first playbook in `playbooks/index.json`. Add
`?playbook=playbooks/<name>.json` or `?playbook=<any URL>` to show another.

The viewer is hands-off on purpose: pan, zoom, click a node to read it, a key,
a summary with brief, assumptions and risks, and a toggle that shows the cost
per row when attachments are present. Tables and flows draw as boxes around
their steps; click a box to see what that table (or the flow's output) will
look like, one example row. Edit JSON lets you change the file in place and
redraw. No node dragging; the layout is automatic.

**Colours and dark mode.** Every colour is a token. The theme follows the
reader's system setting unless `brand.json` fixes it, and the same file can
override any token for your own palette (see USING.md recipe 17).

**Your logo.** The header has a slot left of the title. Fill it per playbook
(`logo` in the file), for the whole viewer (a `brand.json` next to
`index.html`: `{"logo": "brand/logo.svg", "name": "Your company"}`), or for a
single-file build (`--logo path --brand "Your company"`). Empty by default.

**Walkthrough.** A playbook can carry a `storyline`: five to eight steps, each
zooming the canvas to a part of the picture with a caption. Clients get a
"Walk me through it" button; the operator switches it on or off in the file.

**The summary tab.** The first tab (the box icon) is the summary: a short written summary, the playbooks with one line each, a table of the tables and flows they need (kind, name, purpose, credits per row; built ones link to the real thing), costs per playbook, references (the sheet this came from, the call notes) and a version log. `pb log` adds an entry; a save from the page adds one on its own.

**Parts and patterns.** [COMPONENTS.md](COMPONENTS.md) shows every card, shape (decisions are diamonds, a round card marks a start or end), arrow and group with when to use it; `playbooks/_parts.json` is the sheet drawn. `./pb patterns` lists the shapes that come up in every playbook and `./pb pattern` drops one in with consistent ids ([patterns/README.md](patterns/README.md)).

**Editing in the page.** Double-click a box to change its words; the gear opens Settings: scroll zooms or pans, six colour palettes, title and description, the Databar connection status, and saving (a new version of the page when it is a Claude artifact, or a JSON download). The sidebar edits in place, Notion-style: click any text (brief, assumptions, risks and their pins, a card's name, plain sentence, detail, answer, example, notes), type, click outside; Markdown blocks get a toolbar of atoms. The file stays Markdown. The page records every change by field, so `pb pull` merges them into the files and reports a field changed on both sides.

**Two views of the same file.** *Engineer view* shows everything: node types,
method kinds, attachments, costs, risks, the JSON. *Client view* is for the
person who has to approve it: every box shows its plain sentence, the rail
reads what you get, who we go after, what we say, how it works, what we need
from you, things to know. Switch with the buttons in the header; a link can
carry `&mode=client`; a single-file build can open in client view by default
(`--mode client`).

For a file that works with no server, build a single-file copy. Several
playbooks in one file get a tab each:

```bash
python3 tools/build-artifact.py out.html playbooks/local-service-fleet-qualification.json playbooks/outbound-with-reply-handling.json --mode client
```

In Engineer view the button on the canvas, "Show Databar steps & cost", marks
each box with the platform step that runs it and the credits per row, and
totals it for the list.

## Write one

With Claude Code: the skill in [`skill/SKILL.md`](skill/SKILL.md) turns a
brief, a call transcript or a requirements sheet into a playbook, validates it
and publishes the viewer as an artifact. Install it by copying or symlinking
the `skill` folder to `.claude/skills/playbook`.

By hand: copy a file from `playbooks/`, edit, then check it:

```bash
python3 tools/validate.py playbooks/<name>.json
```

The validator applies the five critique rules in the spec (every signal has a
method, every AI or scraper step has a fallback or a listed risk, every
decision has an unknown branch or a reason it does not, every destination is
reached, nothing is attached to a provider unless asked).

## Library

| playbook | what it is for | status |
|---|---|---|
| [Local service fleet qualification](playbooks/local-service-fleet-qualification.json) | Qualify blue-collar service companies in one metro by fleet signals and find who runs the fleet. Evidence per cell, no verdicts. | draft |
| [Cold outbound with reply handling](playbooks/outbound-with-reply-handling.json) | Segment a big market, message each group differently, sort every reply, respect do-not-contact, match signups back to companies reached. Generic, no platform attached. | draft |

## Methods

Different GTM experts think differently. A method file in [`methods/`](methods/)
says what a way of working insists on, in what order, and what it refuses.
`/playbook --method <name>` writes playbooks through that lens. Methods are
written by or with their authors; see `methods/README.md`.

## Databar

Playbooks translate into Databar with little work: a `table` container is a
table (source fields and signals become columns, each method an enrichment or
waterfall column, each destination an exporter), a `flow` container is a flow
in Databar's own config schema (enrichment, waterfall, condition, add-row and
output nodes), a `fan_out` edge is a flow writing many rows into a table at a
different grain.

```bash
python3 tools/compile-databar.py playbooks/local-service-fleet-qualification.json
# → build/<id>.databar.json (machine plan) and build/<id>.databar.md (readable plan)
```

The Databar adapter in [`adapters/databar.json`](adapters/databar.json)
carries one rule: when a waterfall covers the job (company data, emails,
phones, job postings, funding, person by email), attach the waterfall, not a
single provider. The validator warns when a playbook does otherwise.

The plan is a file, not an action. The `/playbook` skill applies it through the
Databar MCP in stage 3, tests on three rows, then writes the created ids back
into the playbook (`--write-back`) so the picture shows what was built. Stage 1
(map) and stage 2 (attach and mock up) never spend anything.

## License

MIT. See [LICENSE](LICENSE). The viewer embeds [dagre](https://github.com/dagrejs/dagre) 0.8.5 (MIT) for layout; nothing else is loaded.

## Roadmap

- Hosted viewer at a public address, reading from this repo
- Run stage 3 end to end on a real list and fix what the compiler gets wrong
- "Push to Databar" for a short shareable link
- More library playbooks: signup triage, partner sourcing, account research
- A real name
