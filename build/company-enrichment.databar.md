# Build plan: Company enrichment with a missing-website branch

Estimated 0 credits per row, about 0 for 2000 rows ($0.0)

## Set before running

- **Minimum employees for a fit** (e.g. 50)
- **Countries that count** (e.g. US; CA; UK)

## Table: Companies
one row = one company · runs: manual

| column | from | example |
|---|---|---|
| Company | input | Northwind Traders |
| Website | input | (empty) |
| Country | input | US |
| Official website? | signal | northwind.example |
| Official website? · source | signal_source |  |
| Industry? | signal | Logistics software |
| Industry? · source | signal_source |  |
| How many employees? | signal | 120 |
| How many employees? · source | signal_source |  |
| Where is the headquarters? | signal | Austin, US |
| Where is the headquarters? · source | signal_source |  |

Steps:
1. **Company database by website** → manual 
2. **AI reads the website** → manual 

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

## Apply in order

1. create_table 'Companies' → create 11 columns → 2 enrichment/waterfall/formula columns → 0 exporters
2. validate_flow_config 'Find the website' → estimate_flow_cost → create_flow → attach to its source table → test on 3 rows
3. write the returned ids into build/<id>.refs.json as {container_id: 'table:<uuid>' | 'flow:<id>'} and run --write-back

## Not compiled (do by hand)

- sources (attach a dataset or upload CSV by hand)
- formula expressions (written in prose; translate)
- column UUID bindings for table_add_row (after tables exist)
