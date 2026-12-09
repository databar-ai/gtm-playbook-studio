# Setup

Two things a machine needs. Nothing else.

1. **Python 3.** `python3 --version` prints 3.9 or newer. Every tool here is standard library only.
2. **Claude Code** with a project folder you work in. The skill installs into that project.

That is the standalone install: map, viewer, client copy, any platform.

Optional, for cost estimates and production builds: **a Databar connection**, either the MCP (OAuth sign-in, no key stored) or the CLI (`pip install databar`). See below.

## Install into a project

```bash
git clone https://github.com/databar-ai/gtm-playbook-studio.git
cd gtm-playbook-studio
./install.sh /path/to/your/project
```

`install.sh` links the two skills into `<project>/.claude/skills/playbook` and `<project>/.claude/skills/playbook-from-link`, appends a short Playbooks section (a heading and one line) to `<project>/CLAUDE.md` so every session knows they exist, and runs `./pb doctor`. Add `--databar` to also write a `databar` entry into `<project>/.mcp.json` (from `.mcp.json.example`); you can run that later, any time.

After pulling a new version, run `./install.sh <project>` again: it replaces a link that no longer resolves (the skill moved from `skill/` to `skills/playbook/` in 0.7.0) and leaves everything else alone.

Then, in Claude Code inside that project:

```
/playbook <a brief, a call transcript, or a requirements sheet>
```

## Skills only, no clone

`npx skills add databar-ai/gtm-playbook-studio` installs the two skills and nothing else. The first time one runs it clones the tools to `~/.gtm-playbook-studio` (git and python3 must be on the machine) and uses them from there; later runs pull updates. `./install.sh` from a clone is still the better route when you want the library playbooks and the showcase next to the skill.

## Verify

```bash
./pb doctor /path/to/your/project
```

It prints one line per check: python, tools, skill link, template validates, and whether a Databar MCP entry or CLI is present. `missing` must be fixed; `optional` is the Databar connection, which you can add later.

## Connecting Databar (optional)

**MCP.** `./install.sh <project> --databar`, or copy `.mcp.json.example` into `<project>/.mcp.json`. It has no headers on purpose: Claude Code then opens a browser sign-in the first time a Databar tool is called. A static key in the headers disables that and fails every start. MCP and CLI access are tied to the Databar plan; if the sign-in refuses, the account needs them enabled.

**CLI.** `pip install databar`, then `databar login --api-key <key>` (the key is in Databar under Settings). The binary may land outside PATH (on a Mac, `~/Library/Python/3.x/bin`); `databar whoami` confirms it works. The CLI gives the agent dry-run cost estimates and bulk runs with CSV output.

What the connection adds: a live catalogue (search the sources, enrichments and waterfalls, and see the fields each one takes in and gives back, so the map is drawn from what exists rather than from memory), a cost per row on every attached step, a 3-row test before any list, and a real build of the tables and flows with the ids written back into the playbook. Without it the playbook is still complete and shareable.

## Updating

```bash
cd gtm-playbook-studio && git pull
```

The skill link points at the clone, so the project picks up the new version at once.

Installed as a Claude Code plugin instead (`/plugin install playbook@gtm-playbook-studio`), the files live in the plugin cache and are replaced on every update: install the plugin to use it, clone the repo to contribute library playbooks or patterns. Customer playbooks live in your own project either way.

## Uninstall

Remove `<project>/.claude/skills/playbook` and `<project>/.claude/skills/playbook-from-link`, the `databar` entry in `<project>/.mcp.json` if you added one, and the Playbooks section in `<project>/CLAUDE.md`.
