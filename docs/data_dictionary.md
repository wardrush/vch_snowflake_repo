# Data Dictionary

Medallion layers, one schema each, in `VCH_CARBON`.

## RAW — append-only landing (all columns VARCHAR)

### `RAW.IMPORT_MANIFEST`
One row per processed source file. Mirrors the pipeline's `import_manifest.csv`.
Key cols: `import_id, source_file_name, source_file_sha256, parser_name,
parser_version, source_report_type, status, rows_parsed, rows_written,
warnings_json, errors_json`. Load control: `_load_id, _loaded_at`.

### `RAW.ENRICHED_LAB_SAMPLES`
DC + BD assays in one wide table (`source_report_type` discriminates). Lineage
keys + provenance + enrichment + DC measures (`organic_matter_pct,
total_carbon_pct, cce_pct, toc_pct`) + BD measures (`bulk_density_raw,
bulk_density_cf, ...`). Full column list in `upstream_contract.md`.

### `RAW.SAMPLING_POINTS`
Master Soil Sheet sampling points: banner (`customer, project, region,
contract_start, total_acres`), PLSS, lat/long (DMS + decimal), `soil_type,
stratification, sample_density, pct_of_field`.

### `RAW.FIELD_ID_REVIEW`
Unresolved field IDs needing manual review: `raw_field_id, normalized_guess,
match_score, candidates_json, review_status`.

### `RAW.LOAD_BATCH`
Per-file load control and the **PERIOD source of truth**:
`load_id, source_file_name, source_file_sha256 (dedupe key), import_id,
period_label (BASELINE|TREATED), period_year, target_table, rows_loaded,
uploaded_by, loaded_at`. View `RAW.LOAD_BATCH_CURRENT` = most recent label per
file.

## STAGING — typed, deduped views

### `STAGING.STG_LAB_SAMPLES`
Typed cast of `ENRICHED_LAB_SAMPLES`; dedupe on `record_hash` (latest load);
joins `period` from `LOAD_BATCH_CURRENT` via `source_file_sha256`. Quality
flags: `is_missing_period, is_unmatched, is_missing_toc`. `report_type` and
`period` upper-cased.

### `STAGING.STG_SAMPLING_POINTS`
Typed cast of `SAMPLING_POINTS`; dedupe on `record_hash`; flag
`is_missing_geo`.

## MARTS — dimensional model (views)

### `MARTS.DIM_OPERATION`
`operation_key` = `MD5(UPPER(operation)|UPPER(company)|UPPER(farmer))`.
Attributes: `operation, company, farmer, project, region`.

### `MARTS.DIM_LOCATION`
`location_key` = `MD5(UPPER(field_id))`. PLSS parts + representative lat/long +
`soil_type, stratification`. Geo sourced from sampling points, falling back to
lab rows.

### `MARTS.FCT_LAB_SAMPLE`
Grain: one row per assay (`lab_sample_key = record_hash`). `report_type`
(DC/BD), `period`, all measures, FKs `operation_key`/`location_key`, quality
flags.

### `MARTS.FCT_SAMPLING_POINT`
Grain: one row per sampling point. Acres, density, % of field, FKs.

## ANALYTICS

### `ANALYTICS.T_CRITICAL(df, conf)` / `CI_HALFWIDTH(n, stddev, conf)`
Student's t critical value + CI half-width UDFs (no scipy).

### `ANALYTICS.TOC_PERIOD_SUMMARY`
`n, mean_toc_pct, stddev_toc_pct` per `operation × location × period` (DC only).

### `ANALYTICS.CARBON_GAIN_CI`
Baseline vs treated side by side; `carbon_gain_toc_pct`; treated-mean 90%/95%
CIs; Welch two-sample `gain_ci95_halfwidth`. See `methodology.md`.

### `ANALYTICS.CARBON_STOCK_MASSBASIS` (phase 2)
`carbon_stock_tc_per_acre` from TOC% × bulk density × depth.

## REPORTS

### `REPORTS.RPT_CARBON_BASELINE_GAINS`
Report-shaped view (quoted, human-readable column names) consumed by
`gen_spreadsheet02`.

### Procedures / stages
`RAW.LOAD_PIPELINE_OUTPUTS(...)`, `REPORTS.GEN_SPREADSHEET02(...)`,
stages `RAW.PIPELINE_DROP` (input) and `REPORTS.GENERATED` (output xlsx).
