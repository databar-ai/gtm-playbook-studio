# Methods

A method is a way of thinking about GTM systems. It changes which signals a
playbook insists on, how steps are ordered, and what it refuses to do. The
`/playbook` skill takes `--method <name>` and uses the file as a lens while
writing a playbook. One skill, many methods.

Rules for a method file:

- One Markdown file per method, named `<kebab-name>.md`, written by or with
  the person whose method it is. Do not publish a method under a real person's
  name without their permission.
- Say what the method insists on, in what order it works, and what it rejects.
  Short. A method that fits on one screen gets used; a manifesto does not.
- Give one example playbook in `playbooks/` that follows it, and link it.

Start from `_template.md`.
