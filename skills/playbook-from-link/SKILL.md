---
name: playbook-from-link
description: Turn a link into a playbook system. Takes a Google Doc, Google Sheet, Google Slides or any public web page, saves it as the brief in the customer folder, then draws the playbook with /playbook. Use when the user gives a URL and asks for a playbook, a map, a system or a diagram out of it. Reads only; never spends credits.
---

# /playbook-from-link <url> [<url> ...] [for <customer>]

`$PB` is the GTM Playbook Studio clone, the parent of this skill's folder, exactly as in /playbook. Read `$PB/QUICKSTART.md` once if you have not this session.

1. **Get the file.** If this session has a Google Drive, Docs or Sheets connector, read the link with it (private files work) and save what you read into `<customer folder>/brief/` as text or CSV. Otherwise run `$PB/pb fetch <url> --out <customer folder>/brief`: a Doc or Slides becomes text, a Sheet becomes one CSV per tab, a web page becomes text, and it prints a preview. If it says the file cannot be read, tell the user in one line that the file must be shared as "Anyone with the link", or pasted, and stop. Never guess what a file contains.
2. **Read everything it saved**, every tab. In a sheet the first tab is usually the rows and the other tabs the rules, the fields wanted or the examples; the column headers are the source `fields[]`. In a doc the headings are the sections of the brief. Note what the file does not say: budget per row, where results go, who reads the output.
3. **Write the brief and draw.** Follow /playbook from Step 0: `pb init-customer` when the folder is new, `pb new`, the ten-line brief from the file, patterns, validate, build, publish. Put the link in `system.json` `references` as `{title, url, note}` and log the version with `pb log`.
4. **Reply** as /playbook does, plus one line on what the file holds that the playbook does not use, and one line on what you assumed because the file did not say.
