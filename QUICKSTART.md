# Quick start (for Claude Code and people in a hurry)

A playbook is one JSON file that draws a data system before it is built: where rows come from, what we find out about each row, how, what we decide, where results go, what the client gets. `SPEC.md` has every field. You do not need it to start; read it only when `pb validate` prints something you do not understand.

## Three commands

```bash
./pb new <id> --dir <folder> [--empty]  # copies the template to <folder>/playbooks/<id>.json and lists it in <folder>/system.json; --empty leaves out the example cards
./pb validate <file.json>             # the spec and critique rules, one line per problem
./pb build <system.json|file.json>    # writes build/<id>.html beside the file (one level up from a playbooks/ folder); --engineer for the full view
```

Also: `./pb fetch <url> --out <folder>/brief` saves a Google Doc, Sheet (one CSV per tab), Slides or web page as files to read (Google files must be shared "Anyone with the link"); `/playbook-from-link <url>` is that plus the draw. `./pb init-customer <name> --root <folder>` makes a customer folder with `system.json`, `playbooks/`, `build/`; `./pb client-copy <file.json>` writes `<id>.client.json` with providers, costs and mechanics stripped and tells you what still leaks; `./pb doctor` checks the machine.

Two more that save the most time. `./pb outline <file.json>` prints the playbook as indented text in reading order: read it after every change when you cannot see the picture. `./pb apply <recipe.json> <file.json>` drops many patterns and raw parts in at once (`patterns/README.md`). `./pb build … --databar mcp|cli|none` stamps what your session has; without it the page says "Not checked".

When the brief is a field list (a CRM setup sheet: "fill these 25 properties"), it belongs in the field registry, not in card text: `./pb fields import <sheet.csv> <file.json> --object company` reads it in, `./pb fields check` says what nothing fills, `./pb fields scaffold <file.json> --into <group>` drafts a signal and a method per unfilled field, and the built page gets a **Fields** tab: one row per field, the step that fills it, the write rule, the condition. `questions[]` holds what only the customer can decide; the client view shows them as "We need you to decide".

## Draw with parts and patterns

`COMPONENTS.md` is the parts sheet: nine card types, three shapes (a decision is a diamond, a round card is a start or end), a titled card (short bold title, longer sentence under it in secondary type), eleven arrow kinds, five group types. `./pb patterns` lists the shapes that come up in every playbook; `./pb pattern <name> <file> --id <prefix> --set key=value …` drops one in with consistent ids. Make the file with `pb new --empty`, start from `start-and-finish`, add one pattern per question, then adjust words (the template's example cards and `start-and-finish` both draw a source, so use one or the other). Three sentences ship as stand-ins and `pb validate` fails until they are rewritten: "We find it.", "We check it is real.", "We find them.". Do not hand-write thirty cards. Three or more ways of answering one question (a waterfall of providers) go in a `stack`: one folded card that opens into a column on a click; the `waterfall` pattern makes one, add the extra ways to its `holds`.

## The summary tab

The first tab (the box icon) is the summary: a short written summary, the playbooks with one line under each, a table of the tables and flows the playbooks need (kind, name, purpose, credits per row), the costs per playbook, then references and versions (the change log). Write the summary in `system.json` (`summary`, Markdown) in two to four lines: what the system does in one sentence; what the reader gives; what they get; the one thing to decide. Give every playbook a one-sentence `summary` of what it is (under 120 characters) and every container a `plain` sentence: those are the lines the tab shows. No provider names. A container with a `url` links its name to the real table or flow; a playbook with `status: live` gets a green chip. Put where it came from in `references` (the sheet, the call notes, the brief) and keep `changelog` honest: `./pb log system.json "what changed" --version 1.2` on every change, before you rebuild. A save from the page adds its own entry.

## Where files go

- Library playbooks (reusable, no customer names): this repo, `playbooks/`.
- Customer work: your own project, `playbooks/<customer>/` (made by `pb init-customer`). The built page lives in that folder's `build/`, never in a scratch directory.

## Standalone, with Databar as the upgrade

Nothing here needs Databar: the map, the viewer, the client copy all work on their own, for any platform. With the Databar MCP or CLI connected, the agent can also see what is actually available: search the sources, enrichments and waterfalls, and read the exact fields each step takes in and gives back. The same playbook can then carry a cost per row, run a 3-row test, and be built for real as tables and flows. If Databar is not connected when a playbook is done, say so in one line and offer it: `./install.sh <project> --databar` for the MCP (OAuth sign-in, no key), or `pip install databar` and `databar login --api-key <key>` for the CLI.

## The order that works

1. Ten lines of brief: inputs, outputs, order of steps, budget per row.
2. Write the playbook. Validate. Build. Share the client copy.
3. With Databar connected and a yes from the user: estimate the cost, test 3 rows, then build the rest. Rewrite the playbook from what was actually built; the first test always changes something.

## What a client may see

Plain sentences, the steps in order, their own numbers. Never provider names, cost per step, hit rates per provider or waterfall order. `pb client-copy` strips the structure and checks the words; fix what it reports by hand.

## Building it for real

Every page has a **Build with Databar** button in the header. The page cannot reach an agent, so the button hands over a ready prompt that carries the whole playbook: paste it into Claude Code in the project that holds the playbook and the agent attaches each step, shows the cost per row, tests 3 rows and builds the tables and flows on a yes. It also shows whether Databar was connected where the page was built, and how to connect it.

## Publishing

Open `build/<id>.html` in a browser, or publish it as a Claude artifact from Claude Code. Republishing to the same artifact keeps the link.

Readers can edit: double-click a box to change its words, or use the gear (Settings) for colours, the title and description, scroll behaviour, where the panel sits (auto, always side, always bottom), the canvas pattern (plain by default, dots or grid) and the Databar status. Edits are kept in their browser until saved. On a Claude artifact, declare the `artifact` and `downloads` capabilities after publishing so the Settings pane can save a new version of the page and offer the JSON; then `pb pull <saved page or json> --into <customer folder>` merges the edits back into the project files field by field (the page records every change with the value it replaced; a field changed on both sides is reported and kept from the file unless `--prefer page`). Pull before every rebuild of a shared page.

The sidebar edits in place: click any text (the brief, assumptions, each risk and its pins, a card's name, plain sentence, detail, answer, example and notes), type, click outside to keep it. Markdown blocks get a toolbar of atoms (heading, bullet, quote, callout, warning, bold, code, link). The file keeps Markdown.
