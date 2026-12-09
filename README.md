# GTM Playbook Studio

Made by [Databar](https://databar.ai/?utm_source=gtm-playbook-studio&utm_medium=readme&utm_campaign=made-by), the data-enrichment platform these playbooks compile to. Drawing is free and vendor neutral; building and running is what Databar does.

**Draw a GTM data system before anyone builds it.** One JSON file describes where rows come from, what you find out about each one, how, what you decide and where the result lands. A viewer draws it as a picture a sales leader can read and a builder can follow. A small CLI validates it, a Claude Code skill writes it from a brief, and a library gives you playbooks to copy.

![A work email waterfall drawn as cards and arrows: the list, three sources tried in order, a check, a sort, two destinations and what the client gets, with a sidebar that reads like a brief](docs/showcase.png)

People plan GTM pipelines in docs, calls and chat threads, and build them in tools nobody else can read. This puts the plan in one picture: what you give, what you get, what it costs per row, and where the weak step is.

## What is in the box

- **A format.** `playbooks/<name>.json`: cards (source, signal, method, decision, destination, outcome, segment, message, note), arrows between them, groups (a table, a flow, a sheet, a tool), stacks (several ways of one job, folded into one card), a written brief, risks pinned to steps, open questions for the customer, a client-facing storyline, and a field registry (every CRM field, the step that fills it, the write rule, the condition, the picklists). [SPEC.md](SPEC.md) has every field; you will not need it to start.
- **A viewer.** `index.html`, one file, no build step, nothing loaded from the network except a font. Pan, zoom, click a card, walk through the storyline, switch between the engineer view (everything) and the client view (plain sentences), open the Fields tab to see the registry as a grid (every cell edits in place, columns can be added) with a jump to the card that fills each field. Readers can edit words in the page and pull the edits back into the file.
- **A CLI.** `./pb`: `new`, `init-customer`, `validate`, `build`, `outline`, `patterns`, `pattern`, `apply`, `fields` (import a field sheet, check, scaffold, export), `client-copy`, `check-client`, `pull`, `log`, `fetch`, `status`, `doctor`. `./pb` alone prints every flag. Python 3.9 or newer, standard library only.
- **A skill for Claude Code.** `/playbook <brief>` turns a brief, a call transcript or a requirements sheet into a validated playbook and a built page; `/playbook-from-link <url>` does the same from a Google Doc, Sheet or web page.
- **A library.** Ready playbooks to copy, below.

## Quick start

```bash
git clone https://github.com/databar-ai/gtm-playbook-studio.git
cd gtm-playbook-studio
./pb doctor                                   # checks python and the tools
./pb build systems/showcase/system.json       # draws the three showcase playbooks
```

Then open `systems/showcase/build/showcase.html` in a browser (double-click the file).

To write your own: `./pb init-customer acme --root ~/work/playbooks` makes a customer folder with a `system.json`; `./pb new qualify --dir ~/work/playbooks/acme --empty` adds an empty playbook and lists it there (drop shapes in with `./pb pattern`, or leave out `--empty` to start from the example cards); `./pb validate ~/work/playbooks/acme/playbooks/qualify.json` tells you what is missing; `./pb build ~/work/playbooks/acme/system.json` draws every playbook in the folder as one page with tabs. With Claude Code, `./install.sh /path/to/your/project` links the skill and `/playbook <brief>` does the writing. [QUICKSTART.md](QUICKSTART.md) is the 300-word version of everything you need.

## For agents

- Claude Code plugin: `/plugin marketplace add databar-ai/gtm-playbook-studio`, then `/plugin install playbook@gtm-playbook-studio`
- Skills CLI: `npx skills add databar-ai/gtm-playbook-studio` (the `/playbook` and `/playbook-from-link` skills; on first use the skill clones the tools to `~/.gtm-playbook-studio`, so git and python3 must be present)
- Any project: `./install.sh /path/to/project --databar`
- [AGENTS.md](AGENTS.md) is the briefing for an agent working in this repo; [llms.txt](llms.txt) is the index
- Install the plugin to use it; clone to contribute (a plugin's folder is replaced on update, so library playbooks only make sense in a clone). Customer work lives in your own project either way

## The showcase: three common jobs, one tab each

`systems/showcase/system.json` draws three library playbooks as one page with a tab per playbook and a summary tab in front. Copy the one closest to your job and change the words.

| tab | the job | what it shows off |
|---|---|---|
| [Work email waterfall](playbooks/email-waterfall.json) | A list of people with a company website comes in; a verified work email goes out, or a short list for a person to fix. | The simplest shape: one question, three sources tried in order (a folded stack), a verification step, a yes/no fork, two destinations. |
| [Company enrichment](playbooks/company-enrichment.json) | Companies arrive with or without a website; the missing sites get found, every company gets industry, size and HQ, and a fit flag. | Branching: a decision that routes rows without a website through a flow, two stacks (search then AI; database then AI), a fit rule with an Unknown branch, a CRM and a working sheet. |
| [Account signals to outreach](playbooks/signals-to-outreach.json) | Target accounts are ranked by hiring, funding and tool signals; hot ones get three named people and a sequence. | Segments and messages, a score, one account row fanning out into a people table, and a nurture list for the cold ones. |

Each tab has a **Walk me through it** button: the storyline lights up the picture left to right, one step at a time, with a caption; the view slides, and zooms out only for a step whose cards would not fit the screen. Every card has a plain sentence for the client view and detail for the engineer view. Build with `--engineer` to see types, method kinds and risks on the canvas.

## How a playbook reads

A **source** card says what each row arrives with. Each **signal** card is one question per row; the **method** cards answer it (database, scraper, AI, formula, human) and dashed arrows say which one runs only if the one before found nothing. A **decision** diamond forks on the answers; **destination** cards say where a finished row lands; **outcome** cards say what the client actually gets. Groups frame the steps that live in one table, one flow, one sheet or one outside tool. A **stack** folds several ways of one job into one card until the reader clicks it.

[COMPONENTS.md](COMPONENTS.md) is the parts sheet with every card, shape, arrow, group and stack and when to use each; `playbooks/_parts.json` is the same sheet drawn. `./pb patterns` lists the shapes that come up in every playbook (a question with a cheap method and a fallback, a yes/no fork, a fan-out) and `./pb pattern` drops one in with consistent ids, so a playbook is written as a handful of patterns and some words, not thirty hand-made cards.

## Two views, one file

**Engineer view** shows everything: card types, method kinds, attachments, cost per row, risks, the JSON. **Client view** is for the person who has to approve it: every card shows its plain sentence, and the sidebar reads what you get, who we go after, what we say, how it works, what we need from you, things to know. `./pb client-copy` writes a copy with providers, costs and mechanics stripped and tells you what still leaks, so what a client sees never names a vendor or a price per step.

![The walkthrough: step 2 of 5, Find their work email, lights up the three ways of finding it and dims the rest, with the step's sentence and a progress bar in a card](docs/walkthrough.png)

*Walk me through it* tells the story one step at a time, left to right: each step lights up the cards it is about, keeps the earlier ones half-lit, and says one thing about them in the client's words. The picture stays put; the view only slides when the next cards are off screen, and zooms out only when a step's cards would not fit.

## Editing in the page

Double-click a card to change its words. The gear opens settings: colours, title, scroll behaviour, where the panel sits (auto, always side, always bottom), the canvas pattern (plain, dots or grid), saving. The sidebar edits in place: click any text, type, click outside; Markdown blocks get a small toolbar. The page records every change by field, and `./pb pull <page.html> --into <folder>` merges them back into the files and reports anything changed on both sides.

## Library

| playbook | what it is for |
|---|---|
| [Work email waterfall](playbooks/email-waterfall.json) | Find and verify a work email for every person on a list, cheapest source first. |
| [Company enrichment](playbooks/company-enrichment.json) | Turn a rough company list into accounts with website, industry, size, HQ and a fit flag. |
| [Account signals to outreach](playbooks/signals-to-outreach.json) | Rank accounts by hiring and funding signals, find people at the hot ones, message each group differently. |
| [Local service fleet qualification](playbooks/local-service-fleet-qualification.json) | Qualify blue-collar service companies in one metro by fleet signals and find who runs the fleet. Evidence per cell, no verdicts. |
| [Cold outbound with reply handling](playbooks/outbound-with-reply-handling.json) | Segment a big market, message each group differently, sort every reply, respect do-not-contact, match signups back to companies reached. |

Library playbooks name no customer and no vendor. Customer work lives in your own project under `playbooks/<customer>/` (`./pb init-customer` makes the folder); share the client copy, never the engineer file.

## Methods

Different GTM experts think differently. A method file in [`methods/`](methods/) says what a way of working insists on, in what order, and what it refuses; `/playbook --method <name>` writes playbooks through that lens.

## Building it for real

The format is vendor neutral: a playbook describes the work, not the tool. Databar is the first platform it compiles to, and the viewer carries a **Build with Databar** button that hands an agent a ready prompt; with the [Databar](https://databar.ai) MCP connected (`./install.sh <project> --databar`), the skill can put a cost per row on each step, test three rows and build the tables and flows for real, writing the ids back into the file. `tools/compile-databar.py` writes the plan as a file first; nothing runs without a yes. Other platforms can add an adapter in [`adapters/`](adapters/).

## Docs

[QUICKSTART.md](QUICKSTART.md) (start here) · [COMPONENTS.md](COMPONENTS.md) (the parts) · [patterns/README.md](patterns/README.md) · [USING.md](USING.md) (one recipe per job) · [SPEC.md](SPEC.md) (every field) · [SETUP.md](SETUP.md) (prerequisites and updating). Mac and Linux; on Windows run `python pb ...` and link the skill by hand.

If this is useful, a star helps other people find it.

## License

Apache 2.0 ([LICENSE](LICENSE)). Use it, change it, build on it, ship what you build with it, commercially or not. The only ask is the one the license makes: keep the [NOTICE](NOTICE) file with copies, so the people who made it stay named. The name and logo are Databar's and are not part of the license, so please give a fork its own name rather than presenting it as the original. The viewer embeds [dagre](https://github.com/dagrejs/dagre) 0.8.5 (MIT, [licenses/dagre.txt](licenses/dagre.txt)).

## Roadmap

- Hosted viewer at a public address, reading from this repo
- Run stage 3 end to end on a real list and fix what the compiler gets wrong
- "Push to Databar" for a short shareable link
- More library playbooks: signup triage, partner sourcing, account research
