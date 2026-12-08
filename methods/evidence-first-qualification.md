# Evidence-first qualification

**By:** the GTM Playbook Studio maintainers · **Best for:** small teams qualifying local or offline businesses, where the owner of the list knows the market better than any data provider

## In one paragraph
Data providers are wrong often enough that an automatic verdict costs more trust than it saves. So the system never says pass or fail. It shows, per company, what it found and where, and a person decides. Cheap structured sources run first, AI research runs last and only as a fallback, and every AI answer may say Unknown.

## Always
- A source or link column beside every signal
- Unknown as a legal answer for any signal an AI step produces
- A seeded first run: put known non-fits in the list to test the flags before trusting them
- Risks pinned to the exact step they belong to

## Order of work
1. Agree the signals with the list owner before picking any provider
2. Structured lookups by domain (company databases, Maps, job boards)
3. Matching and formulas on what came back
4. AI research only for what structured sources could not answer
5. Contacts last, with a non-LinkedIn fallback

## Never
- A pass/fail or score column in the first version
- A phone-number step before emails work
- An AI prompt without "facts about THIS company only, never substitute another company"

## How a playbook written this way looks
- Sources: a known list, one row per company
- Signals: one per question the list owner would ask by hand
- Decisions: none in the qualification table; one tiering decision for contacts
- Destinations: a sheet or table the list owner already reads

## Example
- [Local service fleet qualification](../playbooks/local-service-fleet-qualification.json)
