---
name: playbook
description: Turn a brief, a call transcript or a requirements sheet into a visual GTM playbook (the playbook-master format), validate it, publish the interactive viewer as an artifact, and on request compile it into Databar tables and flows. Use when asked to map, sketch, plan or diagram a data workflow, enrichment pipeline, lead qualification or outbound system before building it. Never spends credits without an explicit go-ahead.
---

# /playbook

Three stages. Stop after each one and show the result; the next stage runs only when the user says so.

## Stage 1: map (default)
Inputs: a sentence, a pasted brief, a CRM call transcript, a requirements spreadsheet, and optionally `--method <name>` (a file in `methods/`) and company context from the user's workspace (a `gtm-context.md` or CLAUDE.md section, never from this repo).

1. Read `SPEC.md` (vocabulary, edge kinds, containers, critique rules) and the method file if given.
2. Write `playbooks/<kebab-id>.json`:
   - `goal` in the user's words, one sentence. `brief` in Markdown: who it is for, when to use it, inputs, how to read the output, what to adjust.
   - `client: {headline, summary}` in the client's words, and a `plain` sentence on every source, segment, signal, message, decision, destination and outcome (and on each container). Client view shows these; the validator warns when one is missing.
   - `segment` nodes when different rows get different treatment, `message` nodes (with `sequence[]`) when something is sent, `outcome` nodes (yielded by destinations) for what the client actually gets.
   - One `signal` per question answered per row, with `answer` (what good looks like) and `example` (one real-looking value).
   - One `method` per way of answering; `fallback` edges for the order; `kind` on each. `fan_out` where one row becomes many.
   - `decision` only where the user forks on answers. "No verdicts" becomes a `note`.
   - `containers[]` when there is more than one grain or a per-row pipeline: tables and flows, each with grain, trigger, holds.
   - `parameters[]` for the knobs a team sets before running. `fields[]` on the source for the columns each row arrives with.
   - `risks[]` pinned to node ids. Be honest about the weakest step.
   - `storyline` when the reader is a client: `enabled: true` and five to eight `steps`, each with a `title`, a one- or two-sentence `text` in the client's words, and `focus` (node or container ids). Tell the story in the order a buyer thinks: where we start, who we go after, what we find out or say, what happens to replies, what they get. Set `enabled: false` when the operator does not want the walkthrough.
   - No `attach` unless the user named a platform. `status: draft`. No customer names in anything that goes into `playbooks/`; a customer-specific map lives in the user's workspace.
3. `python3 tools/validate.py playbooks/<id>.json`. Fix every line.
4. `python3 tools/build-artifact.py <scratch>/<id>.html playbooks/<id>.json --mode client`; when the user wants several playbooks delivered together, write `systems/<id>/system.json` (title, description, logo, playbooks[]) and build with `--system systems/<id>/system.json` (client view by default when the reader is a stakeholder; `--mode engineer` for a builder), publish as an artifact (icon `map`, title = playbook title).
5. Reply: the link, the shape in one line, where it runs (containers), the risks, and the assumptions you made. Offer stage 2 if no platform is attached.

## Stage 2: attach to Databar (on request)
1. Read `adapters/databar.json` first. For each method: if a waterfall there covers the job (company data by domain, website by name, job postings, funding, news, work email by name or by LinkedIn, personal email, phone, person by email), attach the waterfall (`ref: waterfall:<identifier>`) with the inputs the adapter gives. Only when no waterfall covers the job, or the user named a provider, search with the Databar MCP (`search_waterfalls` before `search_enrichments`, then `get_enrichment_details`) and attach a single enrichment. Fill `attach`: `ref`, `name`, `cost_per_row`, `basis`, `inputs` with the real param slugs using `{field}`, `{param}`, `{node.port}` references, and `outputs` for any port another step references.
2. Set `platform: databar`. Validate, rebuild, republish. Report credits per row and the total for `rows.count`.
3. `python3 tools/compile-databar.py playbooks/<id>.json` and show `build/<id>.databar.md`: the tables, columns, flow nodes and the "not compiled" list. This is the mock-up of table and flow structure. Nothing is created yet.

## Stage 3: deploy (only after an explicit yes with the cost in front of the user)
1. Follow `build/<id>.databar.json` in order with the MCP: `create_table`, columns, `add_table_enrichment` / `add_table_waterfall` per step, `add_table_exporter` per destination; for flows `validate_flow_config`, `estimate_flow_cost`, `create_flow`, attach to the source table. Resolve `table_add_row` column UUIDs after the destination table exists.
2. Test on 3 rows before the full list. Show the three rows next to the playbook's examples.
3. Write the ids Databar returned to `build/<id>.refs.json` and run `python3 tools/compile-databar.py playbooks/<id>.json --write-back build/<id>.refs.json`. Rebuild and republish so the picture shows what was built.
4. Report what ran, what it cost, and what the "not compiled" list still needs by hand.

## Rules
- Labels under 90 characters; detail goes in `detail`.
- Every AI step's prompt says: facts about THIS record only, never substitute another; Unknown is a valid answer.
- Never run a full list without the 3-row test. Never skip stage boundaries.
