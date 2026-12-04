# Setup

Three things a machine needs. Nothing else.

1. **Python 3.** `python3 --version` prints 3.9 or newer. Every tool here is standard library only.
2. **Claude Code** with a project folder you work in. The skill installs into that project.
3. **The Databar MCP**, only if playbooks will be attached or deployed to Databar. It signs in with OAuth; no key is stored. See below.

## Install into a project

```bash
git clone https://github.com/databar-ai/playbook-master.git
cd playbook-master
./install.sh /path/to/your/project
```

`install.sh` links the skill into `<project>/.claude/skills/playbook`, adds a `databar` entry to `<project>/.mcp.json` if there is none (from `.mcp.json.example`), appends one line to `<project>/CLAUDE.md` so every session knows the skill exists, and runs `./pb doctor`.

Then, in Claude Code inside that project:

```
/playbook <a brief, a call transcript, or a requirements sheet>
```

## Verify

```bash
./pb doctor /path/to/your/project
```

It prints one line per check: python, tools, skill link, MCP entry, template validates. Fix anything marked `missing`.

## The Databar MCP

`.mcp.json.example` holds the entry. It has no headers on purpose: Claude Code then opens a browser sign-in the first time a Databar tool is called. A static key in the headers disables that and fails every start. Databar access to the MCP is tied to the plan; if the sign-in page refuses, the account needs MCP enabled.

## Updating

```bash
cd playbook-master && git pull
```

The skill link points at the clone, so the project picks up the new version at once.

## Uninstall

Remove `<project>/.claude/skills/playbook`, the `databar` entry in `<project>/.mcp.json`, and the one line in `<project>/CLAUDE.md`.
