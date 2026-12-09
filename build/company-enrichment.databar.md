# Build plan: Company enrichment with a missing-website branch

Estimated 0 credits per row, about 0 for 2000 rows ($0.0)

## Set before running

- **Minimum employees for a fit** (e.g. 50)
- **Countries that count** (e.g. US; CA; UK)

## Table: Companies
one row = one company · runs: manual

| column | type | from | rule | example |
|---|---|---|---|---|
| Company | text | input |  | Northwind Traders |
| Website | text | input |  | (empty) |
| Country | text | input |  | US |
| Industry | select | step (m_facts_db, m_facts_ai) | only if blank, values from industries | Logistics |
| Employees | number | step (m_facts_db, m_facts_ai) | always overwrite | 320 |
| Headquarters | text | step (m_facts_db, m_facts_ai) | only if blank | Rotterdam, NL |

Steps:
1. **Company database by website** → manual  · fills company.industry, company.employees, company.hq
2. **AI reads the website** → manual  · fills company.industry, company.employees, company.hq  
   prompt line: Answer with exactly one of: Logistics, Manufacturing, Software, Services. If none fits, answer Other.
3. **AI reads the website · in list?** → create_column   
   formula: `{{AI reads the website}} == "Logistics" || {{AI reads the website}} == "Manufacturing" || {{AI reads the website}} == "Software" || {{AI reads the website}} == "Services" || {{AI reads the website}} == "Other"`

## Flow: Find the website
one record = one company · runs: per company row

Inputs: 

Nodes:
- `m_check_web` enrichment: Is the website filled in? (no attachment: pick an enrichment)
- `m_web_search` enrichment: Search the name and pick the official site (no attachment: pick an enrichment)
- `m_web_ai` enrichment: AI researcher confirms the site (no attachment: pick an enrichment)
- `if_empty_m_web_search` condition: Search the name and pick the official site found nothing?
- `dec_has_web` condition: Website present?
- `write_m_web_search` table_add_row: Add row to Find the website
- `write_m_facts_db` table_add_row: Add row to Companies
- `write_dst_review` table_add_row: Add row to Working sheet
- `out` output: Result

Returns: 

Apply with: validate_flow_config → estimate_flow_cost → create_flow → add_table_flow (attach to the source table, bind inputs to its columns)

## Lists

- **industries** (Industry): 4 values, "Other" when nothing fits

## Apply in order

1. create_table 'Companies' → create 6 columns → 3 enrichment/waterfall/formula columns → 0 exporters
2. validate_flow_config 'Find the website' → estimate_flow_cost → create_flow → attach to its source table → test on 3 rows
3. write the returned ids into build/<id>.refs.json as {container_id: 'table:<uuid>' | 'flow:<id>'} and run --write-back

## Not compiled (do by hand)

- sources (attach a dataset or upload CSV by hand)
- formula expressions (written in prose; translate)
- column UUID bindings for table_add_row (after tables exist)
- picklist prompt lines: paste each step's constraint.prompt_line into the AI step's prompt
- exporter write rules per field (if_blank / always / append): set them in the exporter's field mapping
