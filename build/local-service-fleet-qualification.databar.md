# Build plan: Local service fleet qualification

Estimated 56 credits per row, about 1680 for 30 rows ($16.8)

## Set before running

- **Metro area** (e.g. Austin, TX)
- **Counties that count as local** (e.g. Travis, Williamson, Hays)
- **Exact hiring titles** (e.g. Fleet Manager; Fleet Coordinator; Director of Fleets; VP of Fleets; Warehouse Manager; Warehouse Coordinator; Logistics Manager; Logistics Coordinator; Director of Logistics; VP of Logistics)
- **Titles to search for contacts** (e.g. Fleet Manager, Fleet Coordinator, Logistics Manager, Warehouse Manager, Service Manager, Facilities Manager, Procurement Manager, Director of Operations, Operations Manager, General Manager, Office Manager, Owner)

## Table: Companies
one row = one company · runs: manual

| column | from | example |
|---|---|---|
| Company name | input | Acme Air & Heat |
| Domain | input | acmeair.example |
| Is there a Google Maps listing in the metro? | signal | Yes · maps.google.com/?cid=… |
| Is there a Google Maps listing in the metro? · source | signal_source |  |
| How many employees, company-wide? | signal | 45 (company database) |
| How many employees, company-wide? · source | signal_source |  |
| What is annual revenue? | signal | $8M–$12M (company database) |
| What is annual revenue? · source | signal_source |  |
| How many branches in the metro's counties? | signal | 3 |
| How many branches in the metro's counties? · source | signal_source |  |
| Is it a franchise? | signal | No |
| Is it a franchise? · source | signal_source |  |
| National brand with a local presence? | signal | No |
| National brand with a local presence? · source | signal_source |  |
| Do photos show 25+ field service vehicles? | signal | Yes · fleet photo on /about |
| Do photos show 25+ field service vehicles? · source | signal_source |  |
| Hiring fleet, warehouse or logistics roles? | signal | Yes · Fleet Coordinator · indeed.com/… |
| Hiring fleet, warehouse or logistics roles? · source | signal_source |  |

Steps:
1. **Company database lookup by domain** → add_table_waterfall company_lookup · 3 cr/row  
   inputs: `company_website` = `{domain}`
2. **Google Maps search: company name + metro** → add_table_enrichment 1918 · 8 cr/row  
   inputs: `query` = `{name} {metro}`, `limit` = `20`
3. **Keep listings whose website matches the domain and whose address is in the named counties** → add_table_enrichment 1024 · 1 cr/row  
   inputs: `model` = `claude-haiku-4-5-20251001`, `text` = `Google Maps results for {name} ({domain}): {m_maps.all_data}. Keep only listings whose website matches {domain} and whose address is in these counties: {counties}. Return JSON with keys listing (Yes/No), listing_link, branch_count.`
4. **Open job postings by domain** → add_table_waterfall job_postings_getter · 3 cr/row  
   inputs: `company_website` = `{domain}`
5. **Match postings against the exact title list** → create_column  · 0 cr/row  
   inputs: `expression` = `any title in {m_jobs.jobs} equals one of {hiring_titles} (case-insensitive) → Yes + the matching link from {m_jobs.job_links}, else No`  
   formula: `any title in {m_jobs.jobs} equals one of {hiring_titles} (case-insensitive) → Yes + the matching link from {m_jobs.job_links}, else No`
6. **AI web research, one prompt per company** → add_table_enrichment 1129 · 5 cr/row  
   inputs: `mission` = `Facts about {name} ({domain}) ONLY; never substitute another company. Answer three questions, each with a source URL or Unknown: 1) Is it a franchise? 2) Does it have a branch or office outside {metro}? 3) Does any photo or article show 25 or more service vehicles?`

Sends to:
- **Sheet tab: Lead Qualification**

## Table: Contacts
one row = one person · runs: written by flow

| column | from | example |
|---|---|---|
| Company | flow | Acme Air & Heat |
| Name | flow | Jane Doe |
| Current title | flow | Fleet Manager |
| Tier | flow | Primary |
| LinkedIn / best link | flow | linkedin.com/in/… |
| Source | flow | Company database |
| Location evidence | flow | Austin, TX (LinkedIn) |

Steps:

Sends to:
- **Sheet tab: Contact Discovery**
  - Company: only if blank
  - Name: only if blank
  - Current title: only if blank
  - Tier: only if blank
  - LinkedIn / best link: only if blank
  - Source: only if blank
  - Location evidence: only if blank

## Flow: Find fleet contacts
one record = one person · runs: per company row

Inputs: `contact_titles`, `domain`

Nodes:
- `m_people` enrichment: People search by domain and title list
- `m_site_contacts` enrichment: Contacts scraped from the company website
- `m_classify` enrichment: Tag each person Primary, Secondary or Neither
- `if_empty_m_people` condition: People search by domain and title list found nothing?
- `dec_tier` condition: Contact tier
- `write_dst_contacts` table_add_row: Add row to Contacts
- `out` output: Result

Returns: `sig_contacts`

Apply with: validate_flow_config → estimate_flow_cost → create_flow → add_table_flow (attach to the source table, bind inputs to its columns)

## Apply in order

1. create_table 'Companies' → create 18 columns → 6 enrichment/waterfall/formula columns → 1 exporters
2. create_table 'Contacts' → create 7 columns → 0 enrichment/waterfall/formula columns → 1 exporters
3. validate_flow_config 'Find fleet contacts' → estimate_flow_cost → create_flow → attach to its source table → test on 3 rows
4. write the returned ids into build/<id>.refs.json as {container_id: 'table:<uuid>' | 'flow:<id>'} and run --write-back

## Not compiled (do by hand)

- sources (attach a dataset or upload CSV by hand)
- formula expressions (written in prose; translate)
- column UUID bindings for table_add_row (after tables exist)
