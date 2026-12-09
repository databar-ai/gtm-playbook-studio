# Using GTM Playbook Studio

One recipe per job. Each one says which file or command to touch and what
you should see. The format itself is in [SPEC.md](SPEC.md); this file is the
how-to.

## 1. Install and open the viewer

Fastest: `./install.sh /path/to/your/project` links the two skills, notes them in the project's CLAUDE.md and runs a check in one go; add `--databar` for the Databar MCP entry (see SETUP.md). The rest of this recipe is the viewer alone.

```bash
git clone https://github.com/databar-ai/gtm-playbook-studio.git
cd gtm-playbook-studio
python3 -m http.server 8000
```

Open http://localhost:8000. You see every playbook listed in `playbooks/index.json`, one
tab each (its `title` and `description` make the header). Any static host works the same way (GitHub Pages, Netlify,
an S3 bucket): the viewer is one HTML file plus the `playbooks/` folder.

## 2. Open a specific playbook, or one from anywhere

Add `?playbook=` to the address:

- a file in the library: `index.html?playbook=playbooks/outbound-with-reply-handling.json`
- any public URL: `index.html?playbook=https://example.com/my-playbook.json`

Add `&mode=client` to open in Client view.

## 3. Switch between Client view and Engineer view

Two buttons in the header. Client view shows each box's plain sentence and a
rail that reads what you get, who we go after, what we say, how it works,
what we need from you, things to know. Engineer view shows everything:
types, method kinds, attachments, costs, risks, the JSON. The choice is
remembered per browser; a link can force it with `&mode=client` or
`&mode=engineer`.

## 4. Write a new playbook

**With Claude Code.** Link the skill once:

```bash
ln -s "$(pwd)/skills/playbook" /path/to/your/project/.claude/skills/playbook
ln -s "$(pwd)/skills/playbook-from-link" /path/to/your/project/.claude/skills/playbook-from-link
```

Then in that project: `/playbook <a brief, a call transcript, or a requirements sheet>`.
It writes `playbooks/<id>.json`, validates it, and publishes the viewer. It
spends nothing and builds nothing on a platform unless you say yes with the
cost in front of you (stage 3).

**By hand.** Copy a file from `playbooks/`, change `id`, `title`, `goal`,
`brief`, then the nodes and edges. Keep every signal answered by a method
and every destination reached. Then:

```bash
python3 tools/validate.py playbooks/<id>.json
```

Fix every line it prints. It applies the critique rules in the spec, warns
about missing plain-language text, and refuses a single provider where a
Databar waterfall covers the job unless `attach.instead_of_waterfall` says why.

## 5. Add a playbook to the library

Append an entry to `playbooks/index.json`:

```json
{"id": "<id>", "file": "playbooks/<id>.json", "title": "…", "status": "draft", "summary": "one line"}
```

Reload the viewer: a new tab appears. Library playbooks carry no customer
names; a map for one customer lives in your own workspace.

## 6. Make a system (several playbooks, one tab each)

A system is a folder with a `system.json` that names it and lists its
playbooks:

```
systems/acme-gtm/
  system.json
  qualification.json        (playbooks can live here, or be referenced from playbooks/)
```

```json
{"spec": "system/0.1", "id": "acme-gtm", "title": "Acme GTM system",
 "description": "The three playbooks we agreed for Q1.", "logo": "logo.svg",
 "playbooks": ["qualification.json", "../../playbooks/outbound-with-reply-handling.json"]}
```

Open it: `index.html?system=systems/acme-gtm/system.json&mode=client`. The
header shows the system's name, description and logo; one tab per playbook.
See `systems/showcase/system.json` for a working one.

Bundle it into one file that needs no server:

```bash
python3 tools/build-artifact.py out.html --system systems/acme-gtm/system.json --mode client
```

`out.html` opens by double-click, travels by email, or publishes as a Claude
artifact. A quick one-off without a system.json also works:
`python3 tools/build-artifact.py out.html playbooks/a.json playbooks/b.json --title "…" --description "…"`.

## 7. Add a logo

Three places, in order of precedence:

1. **One playbook**: add `"logo": "https://…/logo.svg"` (or a data URI) to
   the playbook file; `"logo_alt"` is the alt text.
2. **The whole viewer**: copy `brand.example.json` to `brand.json` next to
   `index.html`, point `logo` at your image (for example `brand/logo.svg`),
   set `name`.
3. **A single-file build**: `--logo path/to/logo.svg --brand "Your company"`
   on `tools/build-artifact.py` (not on `./pb build`, which takes only
   `--engineer`, `--out` and `--databar`); the image is embedded.

Nothing set means no logo. The slot takes any image up to 36px tall.

## 8. Make the walkthrough (storyline)

In the playbook file:

```json
"storyline": {"enabled": true, "steps": [
  {"title": "Start with your list", "text": "One sentence in the client's words.", "focus": ["src_list"]},
  {"title": "Learn eight facts about each company", "text": "…", "focus": ["tbl_companies"]},
  {"title": "What you get", "text": "…", "focus": ["out_calllist"]}
]}
```

`focus` takes node, stack or container ids. Five to eight steps read well.
Write them in the order rows travel, left to right: the source, what is found
out, the decision, where rows land, what the client gets. One idea per step;
several cards in one step is fine when they sit in the same column. Never go
back to the left (the validator notes it).

The walk is the client's story, not a tour of the drawing. Read the titles
in a row and they should make business sense on their own: "Start with your
list", "Find their work email", "Check every address", "Good ones go into your
sequence", "The rest wait on one sheet". Say what happens to their rows or
what they get, in the words they use at work; the text adds what comes out
and what they do with it. How it is done (three ways tried in order, database
first, AI as backup) is detail for the cards, never a step title: "Three
sources, in order" means nothing to a buyer. The validator notes a step that
names the mechanics.

Clients see a "Walk me through it" button. The viewer fits the whole picture
once at a readable size, opens the stacks the walk needs, then each step
lights up its cards, fades the rest and slides sideways only when the lit
cards are off screen; nothing moves mid-walk, and the zoom only changes for a
step whose cards would not fit the screen (it zooms out just enough to show
them all, then the next step comes back). Earlier steps stay half-lit, and a
bar shows progress. `"enabled": false` hides the button.
`"enabled": true` with no `steps` builds a default walk from the source, the
containers from left to right, and the outcomes.

## 9. Write plain-language text for clients

Every source, segment, signal, method, message, decision, destination and
outcome should carry `plain`: one sentence a buyer understands ("We look up
how many people work there"). Containers take `plain` too. Add
`client: {headline, summary}` at the top for the client's title and first
paragraph. The validator lists what is missing.

## 10. Show where it runs (tables and flows)

Add `containers[]`: each with `type` (table, flow, sheet, agent, tool),
`grain` (companies, people), `trigger` (manual, per company row, nightly),
and `holds` (the node ids inside). The viewer draws them as boxes; click a
box for a one-row preview of the table or output. Use a `fan_out` edge where
one row becomes many.

## 11. Attach to Databar and see the cost

Read `adapters/databar.json`. For each method, if a waterfall covers the job
(company data, emails, phones, job postings, funding, person by email),
attach it:

```json
"attach": {"provider": "databar", "ref": "waterfall:company_lookup",
           "name": "Lookup company data", "cost_per_row": 3, "unit": "credits",
           "inputs": {"company_website": "{domain}"}}
```

Otherwise attach a single enrichment (`"ref": "enrichment:1918"`) with its
real input slugs. Set `"platform": "databar"` at the top. In Engineer view
every attached box shows its credits per row, and the Summary tab's Costs
section totals each playbook. The skill does all of this in stage 2 when you ask it to.

## 12. Compile to a Databar build plan

```bash
python3 tools/compile-databar.py playbooks/<id>.json
```

Writes `build/<id>.databar.json` (tables with columns and steps, flows in
Databar's own flow schema) and `build/<id>.databar.md` (readable) beside the
playbook, in the same `build/` folder `pb build` uses. It creates nothing. The skill's stage 3 applies the plan through the Databar MCP,
tests on three rows, then writes the created ids back:

```bash
python3 tools/compile-databar.py playbooks/<id>.json --write-back build/<id>.refs.json
```

## 13. Share a playbook or a whole system

- **File**: build a single HTML file (recipe 6) with `--mode client` and send
  it; it opens offline with tabs, walkthrough and logo.
- **Artifact**: publish that file as a Claude artifact; the client gets a
  link.
- **Link**: host the viewer (recipe 1) and send
  `…/index.html?system=systems/<id>/system.json&mode=client` for a system, or
  `…/index.html?playbook=playbooks/<id>.json&mode=client` for one playbook.
- **Folder**: for someone who has the system installed, send the system
  folder (or a zip of it); they drop it under `systems/` and open it.

## 14. Use an expert's method

`/playbook --method <name> <brief>` reads `methods/<name>.md` as a lens:
what that way of working insists on, in what order, and what it refuses. To
add a method, copy `methods/_template.md`, write it with or as the author,
and point it at an example playbook.

## 15. Move the canvas around

Drag to pan, scroll or pinch to zoom, or use the + / − / Fit buttons at the
bottom right (Settings decides whether the wheel zooms or moves the canvas). Key opens the colour and arrow legend beside them. Click a box
to read it; click a table or flow outline for its preview. Esc clears.
Drag the divider between canvas and text panel to resize it; tap the divider
to collapse the panel. On a phone the panel is a bottom sheet: drag the
handle, or tap it to collapse.

## 16. Edit a playbook in the browser

Engineer view, "Edit JSON" at the top right of the canvas. Change the text,
press Apply: the picture redraws. It refuses a file that breaks the basic
rules and says why. Copy the JSON back into the file when you are happy;
the browser does not save it.

## 17. Change the colours, or switch to dark

Every colour comes from a token. A reader picks System, Light or Dark and one
of six palettes in Settings (the gear); that choice stays in their browser. To
set the default for everyone, or to use your own colours, put a `brand.json`
next to the viewer (or pass `--brand-json brand.json` to `tools/build-artifact.py`):

```json
{
  "mode": "auto",
  "theme":      {"--accent": "#0f766e", "--accent-soft": "#e6f4f1", "--src": "#0f766e", "--sig-line": "#0f766e"},
  "theme_dark": {"--accent": "#5eead4", "--accent-soft": "#113b36", "--src": "#14b8a6", "--sig-line": "#5eead4"}
}
```

`mode` fixes the theme (`light`, `dark`) or leaves it to the system (`auto`);
`theme` applies always; `theme_dark` applies on top when dark is active. The tokens, with
what they colour:

| token | colours |
|---|---|
| `--bg`, `--surface` | page background, panels and boxes |
| `--fg`, `--muted`, `--line` | text, secondary text, borders and dividers |
| `--accent`, `--accent-soft`, `--on-accent` | buttons, selection, links; their soft fill; text on the accent |
| `--src`, `--src-fg` | the source box and its text |
| `--sig-bg`, `--sig-line` | signal boxes |
| `--met-bg`, `--met-line` | method boxes |
| `--seg-bg`, `--seg-line` | segment boxes |
| `--msg-bg`, `--msg-line` | message boxes |
| `--dec-bg`, `--dec-line` | decision boxes and their arrows |
| `--dst-bg`, `--dst-fg` | destination boxes and their text |
| `--out-bg`, `--out-line` | outcome boxes and their arrows |
| `--note-bg`, `--note-line` | notes |
| `--warn`, `--ok` | risk marks; approved and live status |
| `--shadow`, `--shadow-lg` | box and card shadows |

For a permanent change, edit the token block at the top of `index.html`'s
`<style>`: the light values, then the same names twice for dark.

## 18. The credit line

The side panel has a footer that stays put while the panel scrolls: "Made with
GTM Playbook Studio · runs on Databar", linking to the repo and to databar.ai. It is in
every built page, published copies included. Set `"credit": false` in `brand.json`
to remove it from your own deployment.

## 19. Start from a field list (the Fields tab)

Most briefs arrive as a sheet of fields: "fill these 25 HubSpot properties". Put the sheet into the playbook's field registry instead of folding it into card text:

```bash
./pb fields import brief/fields.csv playbooks/<id>.json --object company   # one row per field; header names matched by synonym
./pb fields check playbooks/<id>.json                                       # what nothing fills, bad ids, picklist gaps
./pb fields scaffold playbooks/<id>.json --into tbl_companies               # a signal and a method per unfilled field
./pb fields export playbooks/<id>.json --out fields.csv                     # back to a sheet
```

`import` reads Field / Property name, Internal name, Type, Options, Example, Write rule, Condition, Source and Notes columns (pass `--map "My column=label"` for an odd header); an Options cell becomes a named picklist, a Condition like "Lead type is Advertiser" becomes a `when`, and ids read `<object>.<name>`. It never touches a field that already exists. `scaffold` guesses the method kind from the source hint (AI, data provider, formula, a person) and marks "copy from the company" fields as inherited. Then fix the words on the new cards and merge the signals one lookup answers together.

The built page gets a **Fields** tab (the table icon next to Summary) when a playbook has fields: a grid, one row per field, grouped per object with the inputs first. The columns out of the box: source (CRM: comes with the row; Enriched: we fill it; Updated: comes with the row and we update it), name, internal name, type (a picklist's name links down to its values), sample, source note, filled by (click a step to jump to its card), write rule, condition, needs, cost per row once steps are attached, status and note; the lists (picklists and lookups) sit underneath. It scrolls sideways; the source and name columns stay put. Every cell edits in place, in both views: click a name, sample, source or note to type, pick a source, type, write rule or status from the dropdown, type a condition in words ("Lead type is Advertiser", "Website is blank"), list the filling steps or the needed fields by name. The `+` at the end of the header row adds a column (an owner, a CRM group, whatever the customer's sheet had); the agent does the same by writing `field_columns` in the playbook, and `pb fields import --map "Owner=owner"` reads a sheet column into one. Filter by object, inputs or outputs, "not filled"; search; Copy as CSV. A signal or method card shows "N fields", and its panel lists them with a link into the tab filtered to that card. In the client view the internal name, source note, status and cost columns are hidden.

Questions sit beside assumptions: `questions[]` with `text`, `for` (client, team, both), `pins` (card, group or field ids), `default`, `status`. Open ones show as "Open questions" (engineer) or "We need you to decide" (client), the pinned card carries a `?`, and the Summary tab lists them across playbooks. A destination can carry `review: true` (a person checks every row that lands there), `mode` (create, update, upsert) with `match_on`, and `updates: <source id>` for a round trip; the compiler reads them as exporter settings.

## Edit in the page and bring it back

Double-click any box to change its words (Enter saves, Escape cancels); in the side panel click any text to edit it in place, and Settings > This playbook holds the title, description, client headline and summary. The gear (Settings) has scroll behaviour, where the panel sits, the canvas pattern (plain by default, dots or grid, kept per browser), colour palettes, title and description, the Databar status and the save buttons. On a Claude artifact with the `artifact` capability declared, "Save to this page" writes a new version for everyone with the link; otherwise edits stay in the browser and "Download JSON" keeps them. Back in the project: `pb pull <page.html or file.json> --into playbooks/<customer>` rewrites the playbook files and lists what changed.
