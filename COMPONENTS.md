# Parts: every card, arrow and group, and when to use each

The picture is drawn from these parts and nothing else. Open the sheet to see them: `./pb build playbooks/_parts.json --engineer` and open `build/_parts.html`, or `index.html?playbook=playbooks/_parts.json`. The same file is a worked example of every part.

## Cards

| type | looks like | use it for | must have |
|---|---|---|---|
| `source` | solid violet card | where rows come from: a list, a CRM, a search, a form | `label`; `fields[]` for the columns each row arrives with |
| `segment` | teal card | a slice of the rows treated differently: a vertical, an ICP, a tier | `label`, `criteria` |
| `signal` | white card, violet outline | one question answered per row | `label`, `answer` (what good looks like), `example` |
| `method` | light violet card | one way of answering a signal | `label`, `kind`: `database` / `scraper` / `ai` / `formula` / `human` |
| `message` | pink card | what we say to a segment | `label`, `sequence[]` (the touches, in order) |
| `decision` | **diamond**, amber | a fork on the answers: yes / no, keep / drop, primary / secondary | `label`, `branches[]`; an unknown branch, or a note saying why not |
| `destination` | dark card | where a finished row lands: sheet, CRM, sequencer, agent | `label`; `fields[]` for the columns that land there; `review: true` when a person looks at every row (the eyebrow says so); `mode` create / update / upsert with `match_on` |
| `outcome` | green card | what the client actually gets: meetings, a list they can call | `label` |
| `note` | yellow sticky | a constraint, a trap, a thing someone said on a call | `label` |

Every card may carry `detail` (a short paragraph), `plain` (one sentence a client understands; the client view shows it instead of the label), `notes[]` (short bullets) and `attach` (what runs it on a platform). A card with a listed risk shows `!` in its corner; a card an open question touches shows `?`. A signal that `fills` registry fields shows a "7 fields" chip, and the Fields tab lists every field with the step that fills it.

A card shows one text by default: the label, or in client view the plain sentence. `"card": "titled"` draws two: the label as a short bold title and, under it in smaller secondary type, the plain sentence (or the first paragraph of the detail when there is no plain). Use it when the sentence a reader needs is longer than a name: a step in a waterfall, a method with a condition. Keep the label under 60 characters then.

## Shapes

| `shape` | looks like | use it for |
|---|---|---|
| `rect` | rounded rectangle (default for everything but decisions) | a step, a fact, a place |
| `diamond` | a diamond (default for decisions) | a fork: the arrows out of it are the branches, each labelled |
| `round` | a pill | a start or an end point: the trigger that begins the run, the result a person holds at the end |

Set `shape` on any card to override its default. A decision drawn as a plain dashed card is `"shape": "rect"`.

## Arrows

| kind | from → to | looks like | meaning |
|---|---|---|---|
| `asks` | source or segment → signal | plain | every row here needs this answered |
| `splits` | source → segment | plain | the rows divide into this segment |
| `receives` | segment → message | plain | this segment gets this message |
| `answered_by` | signal → method | plain | this method answers this signal |
| `then` | method → method | plain | the second step works on the first step's output |
| `fallback` | method → method | **dashed** | run the second only if the first found nothing |
| `fan_out` | method → method or destination | **thick** | one input row becomes many output rows |
| `decides` | method → decision | amber | the decision reads this method's output |
| `routes` | decision → destination or method | amber, labelled | one branch; `label` is the branch name (Yes, No, Unknown) |
| `feeds` | method → destination | plain | the output lands here |
| `yields` | destination → outcome | green | this is what the client gets out of it |

Several arrows of one kind between the same two cards merge into one; different kinds between the same two cards fan out side by side.

## Groups

| `type` | looks like | use it for |
|---|---|---|
| `table` | solid frame | a grid of rows, one step per column; `grain` says what one row is |
| `flow` | dashed frame | a per-record pipeline with branches |
| `sheet` | solid frame | a spreadsheet someone owns |
| `agent` | dash-dot frame | an LLM agent that calls the other steps |
| `tool` | dotted frame | an outside tool the rows pass through: a sequencer, a dialer, a CRM |

A group has `id`, `type`, `label`, `grain`, `trigger` (manual, on new row, per company row, API, nightly), `holds[]` (card ids) and, after deployment, `ref`. A card sits in at most one group; outcomes and notes may float outside.

## Stacks

| looks like | use it for |
|---|---|
| one card with two cards peeking under it; a click opens it into a column, the label folds it | several ways of doing one job, tried in order: a waterfall of providers, a cheap check then a dear one, retries |

A stack has `id`, `label` (the job only, "Mobile number", under 40 characters, no digits and none of the words ways, in order, tried, waterfall, fallback: the card's tag already says how many ways and that they run in order, and `pb validate` refuses the rest), `plain`, `holds[]` (two or more card ids, all in the same group) and optional `open`. Folded is the default. The cards keep their group; the stack only changes how they are drawn. The `waterfall` pattern makes one; add more ways to its `holds` for a longer waterfall.

## Icons

The viewer carries a small set of [Lucide](https://lucide.dev) icons (MIT) inlined in `index.html`: box (the summary tab), settings, x, plus, minus, maximize, play, pencil (the hover-to-edit hint), chevron-left, chevron-right, chevron-down, chevron-up, link, info, triangle-alert, lightbulb. `icon('name')` returns the SVG at 16px in the current text colour. Never rotate an icon with a CSS transform inside a card: Safari paints transformed, positioned, clipped or translucent boxes inside the zoomed canvas in the wrong place, so cards use plain colour and the diamond is an SVG polygon under the card (see the comments in `index.html`). To add one, paste the inner paths of `lucide-static/icons/<name>.svg` into the `ICONS` map; no other library is loaded. The Build with Databar button carries the Databar mark instead (`databarMark()`, from the brand kit, drawn in the button's own colour); it is a trademark, not part of the Apache grant, so a fork swaps it for its own.

## Patterns: draw several parts at once

`./pb patterns` lists them; `./pb pattern <name> <file> --id <prefix> --set key=value …` drops one into a playbook with consistent ids. See `patterns/README.md`. Write a playbook as a handful of patterns, then adjust words; do not hand-write thirty cards.

## Rules the validator checks

Every signal is answered by a method. Every AI or scraper method has a fallback or a listed risk. Every decision has an unknown branch or a note saying why not. Every destination is reached. Every segment receives a message or feeds something. Every outcome is yielded by a destination. With groups present, every source, segment, method, message, decision and destination sits in exactly one. Labels stay under 90 characters; the rest goes in `detail`.
