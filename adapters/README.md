# Adapters

An adapter says how a playbook's methods become steps on one platform. The
format stays vendor neutral; the adapter is where platform knowledge lives.

## databar.json

The one rule: **when a waterfall covers the job, attach the waterfall.** A
waterfall runs providers in order until one answers, bills only the provider
that answered, and survives a provider outage. Single providers are for jobs no
waterfall covers (people search by title, Maps, website contacts, AI research,
verification on its own) or when the user asked for one by name.

`waterfalls[]` lists each waterfall with the job it does, the input bindings
to use in `attach.inputs`, its output ports, a typical cost per row, and the
single-provider enrichment ids it replaces. `tools/validate.py` fails a
playbook that attaches one of those ids instead of the waterfall, unless
`attach.instead_of_waterfall` says why.

`gaps[]` lists the jobs no waterfall covers yet (LinkedIn by name, phone by name, phone by email, US-only filtering) with what to attach instead; the skill copies a gap's reason into `attach.instead_of_waterfall` so the validator accepts a single provider there.

`no_waterfall_yet[]` is the short list of jobs that are single enrichments by
nature (people search by title, Maps, website contacts, AI research,
verification on its own), each with the catalogue ids to use.

`client-deny.txt` is the word list `pb client-copy` checks a client copy against: provider names and mechanics that must never reach a customer. Add a line when a new provider joins the catalogue.

Costs are typical, not quoted: a waterfall charges whatever the provider that
answered charges. Run `estimate_flow_cost` or a three-row test for a real
number.

Other platforms: copy the shape, name the file after the platform, and send a
pull request.
