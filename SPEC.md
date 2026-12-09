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

A `destination` may also carry `review: true` (a person looks at every row that
lands there before anything else happens; give it a "why it is here" field), `mode`
(`create` | `update` | `upsert`: what happens to the record in the tool it writes to;
`update` and `upsert` need `match_on`, the field id or ids the record is matched on)
and `updates: <source id>` when the rows go back to the same records they came from
(a round trip; the viewer says so). `human` stays a method kind for a step a person
performs per row (a call, a manual check); "unknown → human review" is a destination
with `review: true`, which is how it was always used in practice.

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
           "name": "Google Maps search for the company’s locations",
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
  {"title": "Start with your list", "text": "One company per row, from your CRM.", "focus": ["src_list"]},
  {"title": "Learn eight facts about each company", "text": "Size, fleet, hiring and more, each with where it came from.", "focus": ["tbl_companies"]},
  {"title": "What you get", "text": "A call list with proof.", "focus": ["out_calllist"]}
]}
```

With a storyline the viewer offers "Walk me through it". The walk reads like
the picture, left to right: the viewer fits the whole picture once at a
readable size, opens every stack the steps need before step 1, and then each
step lights up the ids in `focus` (nodes, stacks or containers), fades the
rest, and slides the view sideways only when the lit cards are off screen.
The cards never move. The zoom stays the same for the whole walk, with one
exception: a step whose cards do not fit the screen at that zoom zooms out
just enough to show them all, centred, and the next step that fits returns to
the walk's zoom. Cards from earlier steps stay half-lit, so the reader sees
the path so far, and a bar shows how far along the walk is. The operator decides whether a playbook has one:
`enabled: false` hides the button, and `enabled: true` with no `steps` builds
a default walk from the source, the containers from left to right and the
outcomes.

Writing steps: a walk is the client's story, not a tour of the drawing. Read
the titles in a row and they should make sense on their own as what happens
to the client's rows: "Start with your list", "Find their work email", "Check
every address", "Good ones go into your sequence", "The rest wait on one
sheet". A title says what happens or what comes out, in the words the client
uses at work (a verb or an outcome, two to six words); the text adds one or
two sentences on what they get from the step and what they do with it. How it
is done (how many ways are tried, in which order, database or AI, cheapest
first) is detail for the cards, not a step: "Three sources, in order" means
nothing to a buyer, "Find their work email" does. The validator notes a step
whose title or text names the mechanics (source, stack, waterfall, method,
enrichment, flow, table, pipeline, provider, API, fallback, "in order").
Five to eight steps, in the order rows travel through the picture (the
source, then what is found out, then decisions, then where rows land, then
what the client gets). One idea per step; a step may cover several cards when
they sit in the same column (three signals, two destinations). Never jump
back to the left: the validator notes a step that sits left of the one before
it.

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
spec        "playbook/0.4"
id          kebab-case, matches the file name
title       short name
summary     one sentence, what this playbook is, said to the reader; the first
            tab shows it under the playbook's name (under 120 characters)
version     "0.1"   (your own number; pb log --version x records the next one in the change log)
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
scope          optional {"kind": "backlog" | "ongoing" | "both", "backlog_rows": 2000,
               "ongoing_rows": "about 50 a week"}: existing records once, new ones as
               they arrive, or both
assumptions[]  things taken as true (what we decided)
questions[]    what only the customer can decide; see below
risks[]        {"text": "...", "nodes": ["m_research"]}  weak spots, by node
objects[] fields[] picklists{} lookups{}   the field registry; see below
nodes[]  edges[]
containers[]   tables, flows and sheets that hold cards (grain, trigger, holds)
stacks[]       several ways of one job drawn as one card (id, label, holds)
storyline      the client walkthrough: {"enabled": true, "steps": [...]}
client         {"headline": "...", "summary": "..."}: the client view's opening words
platform       "databar" when steps carry attachments for that platform
references[]   where the playbook came from (the sheet, the call notes); the summary tab lists them
changelog[]    dated entries written by pb log and by saves from the page
field_columns[] extra columns of the Fields tab
```

`schema.json` is the same format as a JSON Schema, for editors and agents that
want one. `tools/validate.py` is the authority: it checks the critique rules
the schema cannot say.

## Questions (optional): what only the customer can decide

```json
"questions": [
  {"id": "q1", "text": "Vertical is limited to lead type 'Direct or App Publisher', but that value is not in the lead type list. Which values do you mean?",
   "for": "client", "pins": ["company.vertical", "dec_app"], "default": "We read it as Advertiser", "status": "open"}
]
```

An assumption is something we decided; a question is something the customer has to
decide, and a client skims past assumptions. `for` is `client` (default), `team` or
`both`; `pins[]` names the cards, groups, stacks or fields it touches (the viewer
puts a `?` marker on a pinned card); `default` is what we work with until it is
decided; `status` is `open` or `decided`. The client view gets a section "We need you
to decide" with each open question, its default and the cards it touches, and the
summary tab lists the open questions of every playbook. Team questions stay out of
the client view and out of the client copy. `pb validate` counts open questions as
a note, never as an error.

The other notes `pb validate` prints, none a failure: a storyline step that
names the mechanics, or steps out of left-to-right order; an Unknown branch
that lands on a destination nobody reviews; `not priced yet` when paid steps
carry no attachment; R8, a method that fills no field and feeds no decision,
and fields with no example; field keys that are neither built in nor declared
in `field_columns`.

## The field registry (optional): the customer's fields, one row each

Most briefs arrive as a field list ("here are the 25 properties in our CRM, fill
them"). The graph answers "how does the work flow"; the registry answers "what
happens to each field", and the viewer shows it as an editable grid on the **Fields**
tab (every cell edits in place; the edits come back with `pb pull`). One model, two views: a field with no step is a gap, a step that fills no field
is waste, and the validator cross-checks them.

```json
"objects": [
  {"id": "company", "label": "Company", "system": "HubSpot", "key": "domain"},
  {"id": "contact", "label": "Contact", "system": "HubSpot", "key": "email", "parent": "company"}
],
"fields": [
  {"id": "company.name", "object": "company", "label": "Company Name", "type": "text", "example": "Scopely", "role": "input", "write": "never"},
  {"id": "company.lead_type", "object": "company", "label": "Lead Type", "type": "picklist", "options": "lead_types", "example": "Advertiser",
   "write": "if_blank", "filled_by": "m_leadtype_ai", "needs": ["company.description", "company.domain"], "status": "planned"},
  {"id": "company.vertical", "object": "company", "label": "Vertical", "type": "multi_picklist", "options": "verticals", "example": "Games",
   "write": "if_blank", "when": {"field": "company.lead_type", "in": ["Advertiser"]}, "filled_by": ["m_vertical_app", "m_vertical_ai"]},
  {"id": "contact.vertical", "object": "contact", "label": "Vertical", "type": "multi_picklist", "options": "verticals", "inherits": "company.vertical", "write": "if_blank"}
]
```

| key | meaning |
|---|---|
| `id` | `<object>.<name>`, stable, used everywhere a field is referenced |
| `object` | which record type it sits on (defaults to the part of the id before the dot) |
| `label` | the name as the customer's tool shows it |
| `crm_name` | optional: the internal property name, filled at attach time |
| `type` | `text`, `number`, `currency`, `date`, `url`, `email`, `phone`, `picklist`, `multi_picklist`, `bool` |
| `format` | optional: "full country name, not ISO code" |
| `options` | for picklists: the id of a picklist (below) |
| `example` | one real value |
| `role` | `input` (arrives with the row), `output` (we fill it; the default), `both` (arrives sometimes, we fill the gaps). The Fields tab's Source column shows them as CRM / Enriched / Updated |
| `write` | `never`, `if_blank`, `always`, `append` (multi-selects) |
| `when` | optional condition on another field: `{"field", "in": [...]}` / `{"field", "not_in": [...]}` / `{"field", "blank": true}` |
| `filled_by` | one node id or an ordered list (a waterfall): a method, a stack or a signal |
| `needs` | field ids this one depends on |
| `inherits` | the parent object's field this one copies |
| `source_hint` | what the customer said about where it comes from (never shown to a client) |
| `comment` | anything else from the brief |
| `status` | `planned`, `attached`, `tested`, `live` (set by stages 2 and 3) |

Two small changes to existing parts: a `signal` may carry `fills: ["company.country", "company.state"]`
(the card shows a "7 fields" chip, so lumping seven facts into one question stays honest), and
`source.fields[]` / `destination.fields[]` may list field ids as strings instead of inline objects
(inline objects keep working for small playbooks with no registry). A `method` may carry
`picklist: "<id>"` (an AI step constrained to that list), `lookup: "<id>"` (a formula step that reads
a lookup table) or `inherits: "<field id>"` (a copy from the parent).

```json
"picklists": {
  "lead_types": {"label": "Lead Type", "unknown": "review",
    "values": [{"value": "Advertiser", "definition": "Companies that own a mobile app", "examples": ["Scopely", "Headspace"]},
               {"value": "Agency", "definition": "Run campaigns for companies that have a mobile app"}]},
  "countries": {"label": "Country", "values_from": "brief/countries.csv", "count": 242}
},
"lookups": {
  "country_to_office": {"from": "company.country", "to": "company.office_tag", "rows_from": "brief/office-tag.csv", "default": "APAC"}
}
```

A picklist's definitions and examples are exactly what an AI classification prompt
needs, so they live here, not in a `detail` string. Long lists live in a sidecar
file (`values_from`, relative to the playbook) with a `count`; `unknown` says what
happens when nothing fits (`review`, or a value). A lookup is free and exact: the
customer owns the table; the compiler makes it a formula column, not an enrichment.
Paths are relative to the playbook file.

Rules the validator applies to the registry (R1 to R7 are errors, R8 a note):

1. Every field with `write` other than `never` and role `output` or `both` is filled by something: `filled_by` names an existing node, or a signal `fills` it.
2. Every id in `filled_by`, `fills`, `needs`, `inherits`, `when.field` exists; a field's `object` exists in `objects[]` when objects are declared.
3. Every output field reaches a destination on its object (a destination `fields[]` entry, as a string id or an inline object with the same id) or the object has no destination at all.
4. Every picklist field names an existing picklist; `values_from` files exist next to the playbook.
5. Every value in `when.in` / `when.not_in` exists in the picklist of `when.field` when that field has one. (A condition naming a value the list does not have is the mistake this catches; raise it as a question.)
6. `needs` and `inherits` have no cycles.
7. A method of kind `ai` that fills a picklist field carries `picklist: <id>`, so the compiler can constrain the answer and add a check column.
8. Note: a method that fills no field and feeds no decision; a field with no `example`.

The registry lives on the playbook. Playbooks in one system each carry their own;
a child object copies from the parent with `inherits`.

**Custom columns.** The Fields tab shows source (CRM / Enriched / Updated), name, internal name,
type, sample, source note, filled by, write rule, condition, needs, cost, status and note out
of the box. When the
customer's sheet carries more (an owner, a CRM group, a priority), declare each column once
and put the value on each field under the same key:

```json
"field_columns": [{"key": "crm_group", "label": "CRM group", "client": true}, {"key": "owner", "label": "Owner"}],
"fields": [{"id": "company.website", "crm_group": "Company information", "owner": "RevOps", "...": "..."}]
```

A key is lowercase (`[a-z][a-z0-9_]*`) and may not be one of the keys in the table above;
`client: true` shows the column in the client view (hidden otherwise); `width` in px is
optional. The viewer edits these cells like any other and lets a reader add or remove a
column (the `+` at the end of the header row); `pb fields import --map "Owner=owner"`
reads a sheet column into one, `pb fields export` writes them out; the compiler ignores
them. A key on a field that is neither built in nor declared is reported as a note.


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
9. Every `signal` and `method` leads somewhere: an arrow path from it reaches a
   destination, or it fills a field (a note, not a failure).

Also checked: a `risks[]` entry pinned to an id that does not exist fails; a key the spec
does not read (on the playbook, a node, an edge, a container, a stack, a question or a
risk) is reported as a note; a sentence the template or a pattern shipped as a stand-in
(`goal`, `summary`, `client`, `assumptions`, `risks` text, the pattern plains listed in
each pattern's `stand_ins`) fails until it is rewritten.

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
- Should a `note` be able to point at an edge, not only a node?
- Does `brief` want its own sections in the schema, or is free Markdown right?
