# Kestrel & Co. — data pack and implementation lab

This folder is the working dataset for **Section 2 — Run it live** of *The Data Governance Playbook*. It is a complete, runnable implementation: real transactions, synthetic supporting tables, SQL, Python, contracts, Power BI measures and evaluation evidence.

## The company and the data

**Kestrel & Co.** is a composite teaching identity: a UK giftware wholesaler with a trade counter, field sales and a B2B web shop. The company, organisation chart, targets and programme are illustrative. The transactions are real.

`invoices.csv` is a real extract from the **UCI Machine Learning Repository, Online Retail II** dataset (Daqing Chen, 2012). It contains 130 invoice lines across 23 invoices from a UK-based, non-store online giftware retailer, January to March 2011. The transactions, products, prices, countries and customer numbers are unchanged.

- Source: https://archive.ics.uci.edu/dataset/502/online+retail+ii
- DOI: https://doi.org/10.24432/C5CG6D
- Licence: **CC BY 4.0** — reuse and adaptation permitted with attribution.
- Citation: Chen, D. (2012). *Online Retail II* [Dataset]. UCI Machine Learning Repository.

The full dataset is 1,067,371 rows. This extract is deliberately small enough to inspect by eye and stable enough that every reader sees the same numbers. The lab is a **historical replay**: the 2011 slice is loaded into a 2026 governance stack so the controls, contracts and AI layer can be demonstrated without live personal data.

## What is real and what is synthetic

The transaction extract has no names, emails, phones, promised delivery dates, payments or written reviews. Those tables are synthetic and clearly marked:

| File | Rows | Origin | Why it exists |
|---|---:|---|---|
| `invoices.csv` | 130 | **Real** UCI extract | Invoice lines, products, prices, countries |
| `customers.csv` | 16 | Synthetic | CRM records; includes two deliberate duplicates |
| `products.csv` | 84 | Derived + synthetic | Stock codes from real lines; category, supplier and cost are synthetic |
| `suppliers.csv` | 7 | Synthetic | Supplier master |
| `payments.csv` | 25 | Synthetic | Payments, one short payment, one pending, one duplicate |
| `shipments.csv` | 23 | Synthetic | Promised and delivered dates, carriers, late deliveries |
| `reviews.csv` | 23 | Synthetic | Ratings and comments, including accidental PII patterns and one duplicate |
| `invoices_dirty.csv` | 142 | Real + 12 test rows | Landing lab: 3 structural rejects and 9 business-rule exceptions |
| `data_dictionary.csv` | 24 | Synthetic | Column definitions, sensitivity and domain |
| `glossary.csv` | 12 | Synthetic | Business terms used by the catalogue and the assistant |

All names, email addresses and phone numbers are fictional. Emails use `example.com`; phone numbers use reserved drama ranges. Do not treat them as real people.

## The story in one paragraph

The sample contains a £77,183.60 wholesale order (`541431`) cancelled 16 minutes later (`C541433`), export orders, two guest checkouts with no customer number, a low-value order, a short payment, a pending payment, a duplicate payment, and ten late deliveries out of the 21 delivered shipments. Those are teaching conditions, not a claim about the original retailer.

## Folder map

```
data/
  *.csv                     the pack
  sql/
    00_create_database.sql  schemas
    01_staging.sql          text-only staging tables
    02_typed_landing.sql    typed landing + structural quarantine
    03_profile.sql          baseline profile
    04_quality.sql          10 rules, scorecard, issue queue
    05_master_data.sql      match/merge, dimensions, facts, SCD2
    06_governance.sql       classification, masking, RLS, retention, access review
    07_marts.sql            certified revenue, contracts, scorecard
    08_ai.sql               AI context, evaluation, data products
    run_all.sql             SQLCMD include file (load staging first)
  python/
    load_kestrel.py         CSV -> staging
    profile_kestrel.py      profile baseline -> profile/
    run_quality.py          10 rules -> quality/
    ai_guard.py             governed retrieval + eval -> ai/
    requirements.txt
  contracts/
    revenue_daily.yml       revenue contract, schema, quality, change control
    ai_context.yml          allowed AI context, refusal and evaluation rules
  powerbi/
    measures.dax            certified DAX measures
  profile/                  generated profile evidence
  quality/                  generated scorecard, exceptions, rejects
  ai/                       generated evaluation evidence
  run_lab.ps1               one-command lab (SQLCMD + Python)
```

## Quick start

### Option A — local SQL Server

1. Install SQL Server 2022 Developer and the ODBC Driver 18, or run SQL Server in Docker:

```powershell
docker run -e "ACCEPT_EULA=Y" -e "MSSQL_SA_PASSWORD=Kestrel!2026" `
  -p 1433:1433 -d mcr.microsoft.com/mssql/server:2022-latest
```

2. Install Python 3.11+ and the dependencies:

```powershell
cd data
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r python/requirements.txt
```

3. Set the connection string. For the Docker container use SQL authentication:

```powershell
$env:KESTREL_SQL = "mssql+pyodbc://sa:Kestrel!2026@localhost/KestrelGovernance?driver=ODBC+Driver+18+for+SQL+Server&TrustServerCertificate=yes"
```

For a local default instance with Windows authentication:

```powershell
$env:KESTREL_SQL = "mssql+pyodbc://localhost/KestrelGovernance?driver=ODBC+Driver+18+for+SQL+Server&trusted_connection=yes&TrustServerCertificate=yes"
```

4. Run the lab:

```powershell
powershell -ExecutionPolicy Bypass -File .\run_lab.ps1
```

Or run the steps manually:

```powershell
sqlcmd -S localhost -E -i sql/00_create_database.sql
sqlcmd -S localhost -E -i sql/01_staging.sql
python python/load_kestrel.py
sqlcmd -S localhost -E -i sql/02_typed_landing.sql
sqlcmd -S localhost -E -i sql/03_profile.sql
sqlcmd -S localhost -E -i sql/04_quality.sql
sqlcmd -S localhost -E -i sql/05_master_data.sql
sqlcmd -S localhost -E -i sql/06_governance.sql
sqlcmd -S localhost -E -i sql/07_marts.sql
sqlcmd -S localhost -E -i sql/08_ai.sql
```

### Option B — Python only

The profile, quality and AI labs do not need a database:

```powershell
cd data
python python/profile_kestrel.py
python python/run_quality.py --feed dirty
python python/run_quality.py --feed clean
python python/ai_guard.py
```

## What you should see

| Check | Dirty feed | Clean feed |
|---|---:|---:|
| Rows in | 142 | 130 |
| Structural rejects | 3 | 0 |
| Rows checked | 139 | 130 |
| Rows failed any rule | 9 | 0 |
| Row pass rate | 93.53% | 100% |
| Rules failing | 7 of 10 | 0 of 10 |

The dirty feed is the landing lab. It contains 12 seeded test rows: three structural rejects, one duplicate pair, and single defects for blank description, zero quantity, negative price, future date, invalid country, invalid customer and quantity outlier. The clean feed is the production path.

Run `python python/run_quality.py --feed dirty` first, then `--feed clean`. The before/after is the evidence, not a claim.

## Contract test

After `sql/07_marts.sql`:

```sql
EXEC gov.usp_test_revenue_contract;
SELECT * FROM gov.contract_test ORDER BY test_id;
SELECT * FROM mart.vw_exec_scorecard ORDER BY metric;
```

The procedure checks the arithmetic bridge, unique dates, the date boundary, freshness and non-emptiness. It raises an error if any check fails, so it can run in a release pipeline.

## AI evaluation

`python python/ai_guard.py` builds a 24-item corpus from certified metrics, approved glossary terms and redacted reviews, then runs eight evaluation questions:

- 5 answerable questions, each requiring a citation
- 3 refusal cases: personal data, an uncertified number, and no approved source
- measured: retrieval hit@3, refusal accuracy, citation coverage, PII leakage and overall pass rate

It writes `ai/eval.json` and `ai/answers.md`. The script is deterministic; no model call is made. In production, the retriever and refusal layer stay, and an LLM composer is added behind the same checks.

## Notes and traps

- Currency is GBP throughout.
- `Invoice` values beginning with `C` are cancellations. Negative quantities on other invoices are returns.
- Guest checkout is valid: `customer_id` may be null. It should be flagged, not rejected.
- The dirty feed is only for the landing lab. Load `invoices.csv` for the clean production path.
- `reviews.csv` contains accidental PII patterns. The SQL lab excludes those rows from `mart.review_safe`; the Python lab redacts and keeps them. Both are defensible; choose one policy per use case and write it down.
- The review retention schedule is 36 months. Every 2011 review is therefore due in 2026. `gov.usp_apply_retention` defaults to a dry run; passing `@dry_run = 0` deletes from landing and core. That is the point: retention beats convenience.
- The 2011 extract is historical. Do not present it as a current live feed or as the anonymous retailer's internal data.
- If you change the extract, update the expected numbers in the book and the contract tests in the same commit.
