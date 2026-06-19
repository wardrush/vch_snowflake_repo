# Runbook — pipeline → drop → load → report

End-to-end operational flow. Commands use the `snow` CLI (Snowflake CLI) or
SnowSQL; adjust to your tooling. Set up credentials first (see the README
"Snowflake credentials & user setup").

## 0. One-time environment build (idempotent)

Run in order, as a role that can create DBs/roles (`SYSADMIN` + `SECURITYADMIN`,
or `ACCOUNTADMIN`):

```bash
snow sql -f sql/00_setup/01_database_warehouse.sql
snow sql -f sql/00_setup/02_roles_grants.sql
snow sql -f sql/00_setup/03_file_format_stage.sql
snow sql -f sql/01_raw/raw_tables.sql
snow sql -f sql/01_raw/load_batch.sql
snow sql -f sql/02_staging/stg_lab_samples.sql
snow sql -f sql/02_staging/stg_sampling_points.sql
snow sql -f sql/03_marts/dim_operation.sql
snow sql -f sql/03_marts/dim_location.sql
snow sql -f sql/03_marts/fct_lab_sample.sql
snow sql -f sql/03_marts/fct_sampling_point.sql
snow sql -f sql/04_analytics/00_ci_udf.sql
snow sql -f sql/04_analytics/toc_period_summary.sql
snow sql -f sql/04_analytics/carbon_gain_ci.sql
snow sql -f sql/04_analytics/carbon_stock_massbasis.sql
snow sql -f sql/05_reports/rpt_carbon_baseline_gains.sql
```

Then stage the Python and register procs/app:

```bash
snow stage copy python/snowpark/load_pipeline_outputs.py @RAW.PIPELINE_DROP/procs/
snow stage copy python/snowpark/gen_spreadsheet02.py     @RAW.PIPELINE_DROP/procs/
snow sql -f sql/06_deploy_procs.sql

snow stage copy python/streamlit/vch_app.py      @REPORTS.GENERATED/streamlit/
snow stage copy python/streamlit/environment.yml @REPORTS.GENERATED/streamlit/
snow sql -f sql/07_deploy_streamlit.sql
```

> A convenience wrapper that runs all of the above in order lives at
> `sql/run_all.sql` (uses `!source`); use it for a clean rebuild.

## 1. Run the upstream pipeline

In the `vch-labdata-processing` repo:

```powershell
python -m vch_labdata_processing.cli `
  --input-folder .\data\datafiles_receieved03232026_agvise `
  --output-folder .\outputs\manual_run_agvisedatadump_03232026 `
  --uploaded-by your_name
```

## 2. Drop CSVs to the stage

```bash
snow stage copy .\outputs\manual_run_agvisedatadump_03232026\*.csv @RAW.PIPELINE_DROP/
```

## 3. Load with a PERIOD label

Baseline and treated come from **different source files** → load them in two
calls so each file gets the right label:

```sql
CALL RAW.LOAD_PIPELINE_OUTPUTS('BASELINE', 'your_name');   -- drop baseline files first
-- (then drop treated files, or keep them in the stage and)
CALL RAW.LOAD_PIPELINE_OUTPUTS('TREATED',  'your_name');
```

The proc dedupes by `source_file_sha256`: re-dropping the same file is a no-op
(rows rolled back, a `DEDUPE` line in the summary). Confirm:

```sql
SELECT target_table, period_label, rows_loaded, source_file_name
FROM RAW.LOAD_BATCH ORDER BY loaded_at DESC;
```

## 4. Verify models

```sql
SELECT COUNT(*) FROM MARTS.FCT_LAB_SAMPLE;          -- DC + BD assays
SELECT COUNT(*) FROM MARTS.FCT_SAMPLING_POINT;
SELECT * FROM MARTS.DIM_LOCATION;                   -- spot-check PLSS + lat/long
SELECT * FROM ANALYTICS.TOC_PERIOD_SUMMARY ORDER BY field_id, period;
```

## 5. Carbon gain + CIs

```sql
SELECT operation, field_id, mean_baseline, mean_treated,
       carbon_gain_toc_pct, treated_ci95_low, treated_ci95_high, gain_ci95_halfwidth
FROM ANALYTICS.CARBON_GAIN_CI ORDER BY operation, field_id;
```

Regression-check against `ST1639_TOC_pivot.csv`. With the committed seed, see
the expected table in `methodology.md`.

## 6. Generate the report

```sql
CALL REPORTS.GEN_SPREADSHEET02();                       -- all operations
CALL REPORTS.GEN_SPREADSHEET02(NULL, NULL, 'Cedar Hollow Farms');  -- one operation
LIST @REPORTS.GENERATED;
GET @REPORTS.GENERATED/Spreadsheet02_Carbon_Baseline_and_Gains_all_*.xlsx file://./;
```

## 7. Access check (as VCH_ANALYST)

```sql
USE ROLE VCH_ANALYST;
SELECT * FROM REPORTS.RPT_CARBON_BASELINE_GAINS LIMIT 5;   -- works
INSERT INTO RAW.ENRICHED_LAB_SAMPLES (import_id) VALUES ('x');  -- should FAIL (no RAW write)
```

## 8. Streamlit

Open `REPORTS.VCH_APP` in Snowsight (Projects → Streamlit). Upload the sample
CSVs from `data/samples/`, set the period, load, preview counts + the gain
table, and generate the workbook.

## Smoke test with committed seed (no real pipeline needed)

```bash
python data/make_seed.py     # (re)generate data/samples/*.csv
snow stage copy data/samples/stg_disturbed_core_samples__baseline.csv @RAW.PIPELINE_DROP/
snow stage copy data/samples/parsed_sampling_data.csv @RAW.PIPELINE_DROP/
snow stage copy data/samples/import_manifest.csv @RAW.PIPELINE_DROP/
# load baseline, then swap in the treated file and load again
```
