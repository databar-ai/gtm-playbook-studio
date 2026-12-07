# Playbook — spec v0.4 (draft)

A playbook is a picture of a data system *before* anyone builds it. It answers
five questions for a non-engineer: where do rows come from, what do we need to
know about each row, how do we find that out, what do we decide, and where does
the result go. It is vendor neutral. A Databar table, a Clay table, an n8n flow
or a spreadsheet with an intern are all ways of *running* the same map.

The playbook is a JSON file. Every tool (Claude Code skill, viewer, Databar
adapter) reads and writes that file. The drawing is derived from it, never the
other way round.

Three words. A **playbook** is one diagram: a reusable way of running one
motion ("qualify local service companies by fleet size"), one JSON file. A
**system** is what a company or client receives: a named set of playbooks,
one tab each, described by a small `system.json`. A **map** is a playbook
applied to one list for one customer; same format, but it may name the
customer, which a library playbook never does.

## A system

```json
{"spec": "system/0.1", "id": "acme-gtm", "title": "Acme GTM system",
 "description": "The three playbooks we agreed for Q1.", "logo": "logo.svg",
 "status": "draft",
 "playbooks": ["../../playbooks/outbound-with-reply-handling.json", "qualification.json"]}
```

A system may also carry `summary` (Markdown, two to four lines: what the
system does, what the reader gives and gets, the one thing to decide; each
playbook's own one-line `summary` shows under its name on the first,
icon-only tab, above a table of the tables and flows the playbooks need,
each with its purpose and credits per row), `references[]` (`{title, url, note}`: the
sheet this came from, the call notes, the brief) and `changelog[]`
(`{date, version?, summary}`: one line per change; `pb log` appends one and a
save from the page adds one on its own). A single playbook with no system
carries the same three fields itself.

Paths are relative to `system.json`. The viewer opens a system with
`?system=<path or url to system.json>`; the build tool bundles one with
`--system`. The header shows the system's name, description and logo; each
playbook keeps its own description in the panel.

## Node types

| type | one-line meaning | required fields |
|---|---|---|
| `source` | where rows come from (a list, a CRM, a search, a form) | `label` |
| `segment` | a slice of the rows we treat differently (a vertical, an ICP, a tier) | `label`, `criteria` |
| `signal` | a question about each row ("how many employees?") | `label`, `answer` (what a good answer looks like, e.g. "Yes / No / Unknown + link") |
| `method` | how a signal gets answered | `label`, `kind` = `database` \| `scraper` \| `ai` \| `formula` \| `human` |
| `message` | what we say to a segment: an angle and its sequence of touches | `label`, `sequence[]` |
| `decision` | a fork on the answers (keep / drop / unknown, primary / secondary) | `label`, `branches[]` |
| `destination` | where a finished row ends up (sheet, CRM, sequencer, agent) | `label` |
| `outcome` | what the client actually gets: meetings, signups, a list they can call | `label` |
| `note` | a sticky note: a constraint, a trap, a thing someone said on a call | `label` |

Every node also accepts `detail` (a short paragraph), `notes[]` (bullet strings
like "cheap", "needs LinkedIn", "unreliable"), `plain` (one sentence a client
understands; see Modes), `shape` (`rect`, `round`, `diamond`; a decision is a
diamond unless told otherwise, a round card marks a start or end point),
`card` (`titled`: the label is drawn as a short bold title with the plain
sentence, or the first paragraph of the detail, under it in secondary type;
keep the label under 60 characters then) and `attach` (see below). `COMPONENTS.md` shows every part with its look;
`patterns/` are several parts drawn at once (`pb pattern`).
A `signal` may carry `example` (what one real answer looks like; the table
preview uses it). A `source` may carry `fields[]` (the columns each row
arrives with) and a `destination` may carry `fields[]` (the columns that land
there), each with `id`, `label`, `example`.

## Edge kinds

| kind | from → to | meaning |
|---|---|---|
| `asks` | source or segment → signal | every row here needs this answered |
| `splits` | source → segment | the rows divide into this segment |
| `receives` | segment → message | this segment gets this message |
| `answered_by` | signal → method | this method answers this signal |
| `then` | method → method | the second step processes the first step's output |
| `fallback` | method → method | run the second only if the first comes back empty |
| `decides` | method → decision | the decision reads this method's output |
| `routes` | decision → destination (or method) | one branch; `label` is the branch name |
| `feeds` | method → destination | the output lands here |
| `fan_out` | method → method or destination | one input row becomes many output rows (one company → many contacts) |
| `yields` | destination → outcome | this is what the client gets out of it |

Edges carry `from`, `to`, `kind`, optional `label`.

## Attachments (optional, per method)

A playbook is complete without attachments. When the user asks "what would this
cost on Databar", a method gains:

```json
"attach": {"provider": "databar", "ref": "enrichment:1918",
           "name": "Outscraper · Search Google Maps locations",
           "cost_per_row": 8, "unit": "credits", "basis": "20 results × 0.4"}
```

`ref` formats: `enrichment:<id>`, `waterfall:<identifier>`, `source:<dataset_id>`,
`feature:<slug>` (formula, flow, exporter). Other providers use the same shape
with their own `ref` scheme. A renderer sums `cost_per_row` across methods and
shows it only when attachments are switched on.

`attach.inputs` binds the provider's parameters so a compiler can build the
step without guessing: `{"domains": "{domain}", "people_per_company": "10"}`.
Values are strings. `{field}` is a column of the source row or a playbook
parameter, `{node_id.port}` is another method's output, anything else is a
literal, and a string mixing text and references is a template.
`attach.instead_of_waterfall` is a one-line reason when a single provider is attached although a waterfall covers the job (for example "the waterfall needs a LinkedIn URL; this lead has none"); the validator asks for it.

`attach.outputs` names the ports other steps may reference, mapped to the
provider's response-field id (`{"jobtitle": 25294}`), so a compiler can
declare them.

## Modes: the same file, two readers

A playbook has two readers. The **engineer** (GTME, agency, Claude) sees every
node, the method kinds, attachments, costs, risks and the JSON. The **client**
(a founder, an in-house marketer, an agency's customer) sees the story: who we
target, what we find out, what we say, what happens to replies, what they get.

Client mode is derived, not a second file. Every node may carry `plain`, one
sentence a client understands ("We look up how many people work there"); the
viewer shows it instead of `label`, drops type jargon, hides attachments and
the editor, and rewrites the rail as: what you get (outcomes, else
destinations), how it works (containers in order, steps in plain words), what
we need from you (source fields and parameters), things to know (assumptions
and risks). An optional top-level `client: {headline, summary}` overrides the
first lines. The validator warns when a client-facing node has no `plain`.

A viewer link carries the mode (`?mode=client`); a single-file build can set
it as the default. Methods are shown in client mode too, in plain words,
because a client who cannot see how it works will not trust what comes out.

## Storyline (optional): a guided walk for the client

```json
"storyline": {"enabled": true, "steps": [
  {"title": "Where we start", "text": "Your list, one company per row.", "focus": ["src_list"]},
  {"title": "What we find out", "text": "Eight facts per company, each with its source.", "focus": ["tbl_companies"]},
  {"title": "What you get", "text": "A call list with proof.", "focus": ["out_calllist"]}
]}
```

With a storyline the viewer offers "Walk me through it". Each step zooms the
canvas to the ids in `focus` (nodes or containers), dims everything else and
shows the title and text as a caption. The operator decides whether a
playbook has one: `enabled: false` hides the button, and `enabled: true` with
no `steps` builds a default walk from the source, the containers in order and
the outcomes. Steps should read as a sales narrative, five to eight of them.

## Containers (optional): where each step runs

A playbook without containers is a flat per-row plan. Add `containers[]` to
say where things live and when they run:

```json
{"id": "flow_contacts", "type": "flow", "label": "Find fleet contacts",
 "grain": "people", "trigger": "per company row",
 "holds": ["sig_contacts", "m_people", "m_site_contacts", "m_classify", "dec_tier"],
 "ref": null}
```

- `type`: `table` (a grid of rows, one step per column), `flow` (a per-record
  pipeline with branches), `sheet` (a spreadsheet someone owns), `agent` (an
  LLM agent that calls the others), `tool` (an outside tool the rows pass
  through: a sequencer, a dialer, a CRM).
- `grain`: what one row is (companies, people, deals). A `fan_out` edge is how
  rows move from one grain to another.
- `trigger`: plain words: manual, on new row, per company row, API, nightly.
- `holds`: node ids. A node sits in at most one container; notes may float.
- `ref`: filled in after deployment with the real id (`table:<uuid>`,
  `flow:<id>`), so the playbook stays a live record of what was built.
- `url`: optional, the page where the built table or flow lives; the summary
  tab links the name to it. Only a real address, never a guessed one.
- `plain`: one sentence on what it is for; the summary tab shows it as the
  container's purpose.

Table and flow are generic words. Databar, Clay, n8n and Make all have both.
Set `platform` at the top level when the attachments are bound to one of
them; leave it out for a generic playbook.

## Stacks (optional): several ways of one job, folded

A waterfall of five providers is five method cards and four `fallback`
arrows. A stack folds them into one card until the reader clicks it:

```json
{"id": "stack_mobile", "label": "Mobile number",
 "plain": "We try the cheaper way first and only pay for the next when it finds nothing.",
 "holds": ["m_phone", "m_phone_by_email", "m_pdl"], "open": false}
```

The label names the job and nothing else ("Mobile number", "Work email"):
the viewer draws the tag "3 ways, in order" above it, so a label that
repeats the count or the order reads twice. Folded, the card shows that tag,
the label, the plain sentence and the ways in one line, with two cards
peeking under it; arrows in and out attach to the card. Open, the cards sit in a column under the label and the arrows attach
to each card; the label folds it again. `open: true` starts it open. The
cards keep their place in their container (all in the same one); the stack
is only how they are drawn. `stacks[]` sits at the top level next to
`containers[]`; the `waterfall` pattern makes one.

## Parameters (optional)

`parameters[]` are the knobs a team sets before running: a metro area, a list
of exact titles, a threshold. Each has `id`, `label`, `example`, optional
`detail`. Methods reference them as `{id}` in `attach.inputs`.

## Top-level fields

```
spec        "playbook/0.2"
id          kebab-case, matches the file name
title       short name
summary     one sentence, what this playbook is, said to the reader; the first
            tab shows it under the playbook's name (under 120 characters)
version     "0.2"
status      draft | in_review | approved | building | live
approver    name of the person who approved it, or null
tags[]      a few words for the library
logo        optional: URL or data URI shown left of the title (the agency's or
            client's mark); `logo_alt` is its alt text
palette     optional: a colour set the viewer offers in Settings (violet, slate,
            forest, ocean, ember, mono); a reader's pick is saved here
goal        one sentence, the outcome in the user's words
brief       Markdown: who it is for, when to use it, inputs, how to read the
            output, what to adjust per team (headings, bullets, bold only)
owner       who asked for it (maps only; playbooks leave it out)
rows        {"count": 30, "unit": "companies"}   (optional, drives cost totals)
assumptions[]  things taken as true
risks[]        {"text": "...", "nodes": ["m_research"]}  weak spots, by node
nodes[]  edges[]
```

## Rules a critique pass should check

1. Every `signal` has at least one `answered_by` edge.
2. Every `method` of kind `ai` or `scraper` has a `fallback` or a `risks[]` entry.
3. Every `decision` has an "unknown" branch unless `notes` says why not.
4. Every `destination` is reached by something.
5. Nothing is attached to a provider unless the user asked for it.
6. When containers exist, every source, segment, method, message, decision and
   destination sits in exactly one. Outcomes and notes may float.
7. Every `segment` receives a message or feeds something.
8. Every `outcome` is yielded by a destination.

## Compiling to a platform

`tools/compile-databar.py` turns a playbook with `platform: databar` into a
build plan: one Databar table per `table` container (columns from source
fields and signals, one enrichment or waterfall per method, exporters per
destination) and one flow config per `flow` container (enrichment, waterfall,
condition, table_add_row and output nodes in Databar's own flow schema). The
plan is a file; a person or the `/playbook` skill applies it through the
Databar MCP and writes the resulting ids back into `containers[].ref`.

## Open questions (for the next real map)

- Do signals need a per-row vs per-list distinction? (branch count is per-row,
  "exhaustive list of HVAC companies in one metro" is per-list)
- Is `human` a method kind or a destination? A client's "unknown → human review"
  reads as both.
- Should a `note` be able to point at an edge, not only a node?
- Does `brief` want its own sections in the schema, or is free Markdown right?
