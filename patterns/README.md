# Patterns

A pattern is several parts drawn at once with consistent ids: the shapes that come up in every playbook. Write a playbook as a handful of patterns, then adjust the words.

```bash
./pb patterns                                   # list, with each one's parameters, examples and the ids it makes
./pb pattern waterfall playbooks/acme.json --id mobile --set question="Mobile number?" --set job="Mobile number" --set answer="A live mobile, or Unknown" --set first="Phone providers by LinkedIn" --set second="People database by name" --set plain="A mobile number, confirmed as live." --into tbl_leads
```

`--id` is the prefix every new card gets (`sig_mobile`, `m_mobile_1`, `m_mobile_2`). `--set key=value` fills a parameter; a parameter with a default may be left out (`source` defaults to `src_list`). `--into <group id>` adds the new cards to that group's `holds`, which the validator wants when groups exist. Existing ids are never overwritten; the command refuses instead. A pattern may ship a sentence as a stand-in (`stand_ins` in its file: "We find it.", "We check it is real.", "We find them."); `pb validate` fails until it is rewritten.

| pattern | draws |
|---|---|
| `start-and-finish` | a source with fields, a destination, a round outcome: the frame of every playbook |
| `find-then-verify` | a question, a lookup, then a verifier (email, phone, website); `--set verify_kind=ai` when the check is an AI step |
| `waterfall` | a question, a cheap method, a dearer fallback drawn with the dashed arrow |
| `decision-yes-no` | a diamond with Yes and No branches, fed by a method |
| `decision-with-unknown` | a diamond with Yes, No and Unknown branches |
| `fan-out` | a question whose answer is many rows, drawn with the thick arrow |
| `lookup` | a free, exact mapping from one field to another through a table the customer owns (adds a `lookups` entry) |
| `classify` | AI picks one value from a named picklist; a clear match goes on, an unclear one lands in a review queue |
| `inherit` | a child record copies a field from its parent (a contact takes the company's vertical) |
| `gate` | a fork that decides whether the next steps run at all: Run or Skip |
| `review-queue` | a destination marked `review` with the reason each row is there, and the outcome it gives |

A pattern file is plain JSON: `params[]` (id, label, example), `defaults`, `nodes[]` and `edges[]` with `{placeholders}`; it may also add `stacks[]`, `fields[]`, `questions[]`, `picklists{}` and `lookups{}`. Add one by copying the closest file. Keep it small; a pattern that needs a paragraph to explain is two patterns.

## Many at once: `pb apply`

One call per shape is slow for a real playbook. Put the patterns in a recipe and apply them together:

```json
{"patterns": [
   {"pattern": "start-and-finish", "id": "crm", "set": {"source": "Companies as HubSpot has them", "source_plain": "Your companies, one per row.", "destination": "Back to HubSpot", "destination_plain": "Each company goes back with the new fields.", "outcome": "Companies your reps can qualify", "outcome_plain": "Companies your reps can qualify."}},
   {"pattern": "classify", "id": "leadtype", "set": {"question": "Lead type?", "picklist": "lead_types", "inputs": "the website and description", "matched_to": "dst_crm", "review_to": "dst_review", "plain": "Which kind of company this is.", "source": "src_crm"}, "into": "tbl_companies"},
   {"pattern": "review-queue", "id": "review", "set": {"label": "Needs a look", "plain": "Rows we could not settle land on one sheet.", "reason_example": "no clear lead type", "outcome": "A short list of judgment calls", "outcome_plain": "A short list of judgment calls."}, "into": "sheet_review"}
 ],
 "containers": [{"id": "tbl_companies", "type": "table", "label": "Companies", "grain": "companies", "trigger": "manual", "plain": "One row per company.", "holds": ["src_crm", "dst_crm"]},
                {"id": "sheet_review", "type": "sheet", "label": "Review sheet", "grain": "companies", "trigger": "on new row", "plain": "A sheet someone owns.", "holds": []}],
 "picklists": {"lead_types": {"label": "Lead Type", "values": [{"value": "Advertiser", "definition": "Owns a mobile app"}, {"value": "Agency", "definition": "Runs campaigns for app owners"}, {"value": "Other"}], "unknown": "review"}},
 "questions": [{"id": "q_budget", "text": "Is there a budget per row for phone numbers?", "for": "client", "status": "open"}]}
```

```bash
./pb apply recipe.json playbooks/acme.json
```

Every pattern and every raw part (`nodes`, `edges`, `stacks`, `containers`, `fields`, `objects`, `picklists`, `lookups`, `questions`, `risks`) is checked together first; an id clash, a missing parameter or an arrow to a card that does not exist anywhere means nothing is written (exit 1). `into` on a pattern adds its cards to that group. Then `./pb validate` and `./pb outline` to read the result.
