# Quick start (for Claude Code and people in a hurry)

A playbook is one JSON file that draws a data system before it is built: where rows come from, what we find out about each row, how, what we decide, where results go, what the client gets. `SPEC.md` has every field. You do not need it to start; read it only when `pb validate` prints something you do not understand.

## Three commands

```bash
./pb new <id> --dir <folder>          # copies the template to <folder>/playbooks/<id>.json
./pb validate <file.json>             # the spec and critique rules, one line per problem
./pb build <system.json|file.json>    # writes build/<id>.html next to it; add --engineer for the full view
```

Also: `./pb init-customer <name> --root <folder>` makes a customer folder with `system.json`, `playbooks/`, `build/`; `./pb client-copy <file.json>` writes `<id>.client.json` with providers, costs and mechanics stripped and tells you what still leaks; `./pb doctor` checks the machine.

## Where files go

- Library playbooks (reusable, no customer names): this repo, `playbooks/`.
- Customer work: your own project, `playbooks/<customer>/` (made by `pb init-customer`). The built page lives in that folder's `build/`, never in a scratch directory.

## The order that works

1. Ten lines of brief: inputs, outputs, order of steps, budget per row.
2. If the system runs on Databar: build it and test 3 rows there first.
3. Then write the playbook from what was built. Validate. Build. Share the client copy.

A playbook written before the first test will be rewritten after it. Write it once, after.

## What a client may see

Plain sentences, the steps in order, their own numbers. Never provider names, cost per step, hit rates per provider or waterfall order. `pb client-copy` strips the structure and checks the words; fix what it reports by hand.

## Publishing

Open `build/<id>.html` in a browser, or publish it as a Claude artifact from Claude Code. Republishing to the same artifact keeps the link.
