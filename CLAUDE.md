# GTM Playbook Studio (this clone)

Read `AGENTS.md` first, then `QUICKSTART.md`. The user-facing docs are the README, QUICKSTART.md, COMPONENTS.md, USING.md, SETUP.md and SPEC.md; keep them in step with any change to `pb` or `index.html`.

- `./pb validate playbooks/<name>.json` on every library playbook you touch; `./pb build systems/showcase/system.json` before a push that changes the viewer.
- No customer names, no vendor names and no real prices in `playbooks/`, `systems/` or `docs/`.
- `index.html` stays a single file with dagre embedded and nothing fetched at run time but a font. Never put a transform, clip-path, position or opacity on a box inside a card (Safari paints it in the wrong place); see the comments in `index.html`.
- Built pages (`build/*.html`), refs and status files are ignored by git; built pages are published, not committed. The compiled Databar plans (`build/<id>.databar.json` and `.md`) of library playbooks that carry attachments are tracked; recompile them when the playbook changes.
- The Databar name and mark are trademarks outside the Apache grant (`NOTICE`); the credit footer and the Build with Databar button are the only Databar-specific parts of the viewer.
