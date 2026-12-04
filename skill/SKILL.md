---
name: playbook
description: Turn a brief, a call transcript or a requirements sheet into a visual GTM playbook (the playbook-master format), validate it, build the viewer page and publish it as an artifact, and on request attach it to Databar or build it there. Use when asked to map, sketch, plan or diagram a data workflow, enrichment pipeline, lead qualification or outbound system. Never spends credits without an explicit go-ahead.
---

# /playbook

The repo this skill lives in is the playbook-master clone (this file is `<clone>/skill/SKILL.md`, so the clone is the parent of this file's folder; from a project, `.claude/skills/playbook/..` resolves to it). Call it `$PB` below. Every command is `$PB/pb ...`; never read `SPEC.md` unless `pb validate` prints a line you cannot fix from the template.

## Step 0: orient (one read, two commands)

1. Read `$PB/QUICKSTART.md`. That is all the format you need to start.
2. Decide where the file lives. Customer work goes in the user's project under `playbooks/<customer>/`; make it with `$PB/pb init-customer <name> --root <project>/playbooks` if it does not exist. A reusable, customer-free playbook goes in `$PB/playbooks/`.
3. `$PB/pb new <id> --dir <that folder> --title "..."` copies the template. Edit the copy; do not start from a blank file.

## Stage 1: map

Write the ten-line brief first, in the file's `brief`: who it is for, inputs (the columns each row arrives with), outputs, the order of steps, budget per row. Then the nodes:

- `source` with `fields[]`; one `signal` per question, each with `answer` and `example`; one `method` per way of answering with `kind`; `decision` only where the user forks; `destination` and `outcome` for what the client gets; `segment` and `message` only for outbound.
- `plain` on every source, segment, signal, message, decision, destination, outcome and container. Client view shows these.
- `containers[]` when there is more than one grain or a per-row pipeline. `risks[]` pinned to node ids, honest about the weakest step. `storyline` with five to eight steps when a client will read it.
- No `attach`, no provider names, no credit figures unless the user asked for Databar. `status: draft`.

Then: `$PB/pb validate <file>` and fix every line. `$PB/pb build <system.json or file>` writes `build/<id>.html` next to it (client view by default; `--engineer` for a builder). Publish that file as an artifact (icon `map`, title = the system or playbook title). Republish to the same artifact to keep the link.

Reply with: the link, the shape in one line, where it runs, the risks, the assumptions you made.

## Stage 2: attach to Databar (on request)

Read `$PB/adapters/databar.json`. When a waterfall there covers the job, attach the waterfall (`ref: waterfall:<identifier>`) with the inputs the adapter gives. When the adapter's `gaps` list names the job, no waterfall exists: attach a single enrichment and copy the gap's reason into `attach.instead_of_waterfall`. Otherwise search with the Databar MCP (`search_waterfalls` before `search_enrichments`, then `get_enrichment_details`). Fill `attach`: `ref`, `name`, `cost_per_row`, `basis`, `inputs` with real param slugs, `outputs` for ports other steps read. Set `platform: databar`. Validate, build, republish. Report credits per row and the total for `rows.count`.

`python3 $PB/tools/compile-databar.py <file>` writes `build/<id>.databar.md`, the mock-up of tables and flows. Nothing is created yet.

## Stage 3: build on Databar (only after an explicit yes with the cost in front of the user)

The order that works: build the smallest version on Databar, test 3 rows, then write the playbook from what was actually built. A playbook written before the first test gets rewritten after it.

1. Follow `build/<id>.databar.json` through the MCP: `create_table`, columns, `add_table_enrichment` / `add_table_waterfall` per step; for flows `validate_flow_config`, `estimate_flow_cost`, `create_flow`, `add_table_flow`.
2. Test on 3 rows. Read results by saving `get_table_rows` to a file and parsing it; a flow column is large. Then the full list only on a second yes.
3. Write the ids Databar returned to `build/<id>.refs.json`, run `compile-databar.py <file> --write-back build/<id>.refs.json`, rebuild, republish.
4. Report what ran, what it cost, and what still needs a hand.

## Before anything reaches a customer

`$PB/pb client-copy <file>` writes `<id>.client.json` with attachments, parameters, notes and cost text removed and lists any provider name or credit figure still visible. Fix those by hand in labels, detail, brief and storyline. Build and share the client copy, never the engineer file. Provider names, cost per step, hit rates per provider and waterfall order never appear in anything a client sees.

## Rules

- Labels under 90 characters; detail goes in `detail`.
- Every AI step's prompt says: facts about THIS record only, never substitute another; Unknown is a valid answer.
- Never run a full list without the 3-row test. Never skip a stage boundary. State the credit estimate before any run.
- Built pages live in the customer folder's `build/`, never in a scratch directory.
