# Contributing

Thanks for looking. The repo is small on purpose: a format (`SPEC.md`), one viewer file (`index.html`), a CLI (`pb`), two skills and a library of playbooks. Most contributions are one of three things.

## A new library playbook

1. `./pb new <kebab-id> --dir playbooks` and fill it in by `QUICKSTART.md`; `COMPONENTS.md` says which card to use when, `./pb patterns` lists the shapes that come up in every playbook.
2. `./pb validate playbooks/<id>.json` until it prints only notes you accept. `./pb outline playbooks/<id>.json` shows the playbook as text in reading order; read it once.
3. A `storyline` with five to eight steps written as the client's story (what happens to their rows, not how the drawing works; see "Writing steps" in `SPEC.md`), `plain` on every card, `client.headline` and `client.summary`.
4. Add a row to the library table in `README.md` and a line to `playbooks/index.json`.

Rules for anything under `playbooks/`, `systems/` and `docs/`: no customer name, no vendor or data-provider name, no real price. Describe the job ("company data by website, several databases in turn"), never the supplier. Customer work lives in your own project under `playbooks/<customer>/` (`./pb init-customer`), never here.

## A change to the viewer or the CLI

- `index.html` stays one file with no build step and nothing fetched at run time but a font. Cards inside the canvas stay flat: no transform, clip-path, position or opacity on a box inside a card (Safari paints it in the wrong place).
- Run `./pb build systems/showcase/system.json` and open the built page in a browser before you push; the three showcase playbooks exercise most of the viewer.
- Keep the docs in step: `README.md`, `QUICKSTART.md`, `COMPONENTS.md`, `USING.md` for people, `AGENTS.md` and `skills/*/SKILL.md` for agents, `SPEC.md` for the format. A feature that no doc mentions does not exist.

## A fix to the docs

Say what is true now and where you checked it. Short sentences, no marketing.

## Licence and marks

Apache 2.0 (`LICENSE`). The Databar name and mark are trademarks outside the licence (`NOTICE`); a fork keeps the licence and replaces the name and the mark.
