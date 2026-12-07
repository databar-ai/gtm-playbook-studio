# Patterns

A pattern is several parts drawn at once with consistent ids: the shapes that come up in every playbook. Write a playbook as a handful of patterns, then adjust the words.

```bash
./pb patterns                                   # list, with each one's parameters and examples
./pb pattern waterfall playbooks/acme.json --id mobile --set question="Mobile number?" --set job="Mobile number" --set answer="A live mobile, or Unknown" --set first="Phone providers by LinkedIn" --set second="People database by name" --set plain="A mobile number, confirmed as live." --into tbl_leads
```

`--id` is the prefix every new card gets (`sig_mobile`, `m_mobile_1`, `m_mobile_2`). `--set key=value` fills a parameter; a parameter with a default may be left out (`source` defaults to `src_list`). `--into <group id>` adds the new cards to that group's `holds`, which the validator wants when groups exist. Existing ids are never overwritten; the command refuses instead.

| pattern | draws |
|---|---|
| `start-and-finish` | a source with fields, a destination, a round outcome: the frame of every playbook |
| `find-then-verify` | a question, a lookup, then a verifier (email, phone, website) |
| `waterfall` | a question, a cheap method, a dearer fallback drawn with the dashed arrow |
| `decision-yes-no` | a diamond with Yes and No branches, fed by a method |
| `decision-with-unknown` | a diamond with Yes, No and Unknown branches |
| `fan-out` | a question whose answer is many rows, drawn with the thick arrow |

A pattern file is plain JSON: `params[]` (id, label, example), `defaults`, `nodes[]` and `edges[]` with `{placeholders}`. Add one by copying the closest file. Keep it small; a pattern that needs a paragraph to explain is two patterns.
