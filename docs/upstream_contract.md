# Upstream Contract — what VCH Snowflake consumes

This warehouse is the **archive + analytics + reporting** layer on top of the
[`vch-labdata-processing`](https://) pipeline. That pipeline owns all the hard
work — content-based parser routing, header/metadata parsing, PLSS field-ID
normalization, lab↔sampling matching, and lineage. **Snowflake does not parse
workbooks or re-do matching.** We ingest its already-enriched output.

> ⚠️ **Schema pinned from the plan, not from a live export.** The exact
> enriched-export filenames/columns are still being finalized upstream (see
> *Open items*). The columns below mirror the canonical dataclasses described
> in the project plan. When the first real export is fixed, reconcile **this
> file and `sql/01_raw/raw_tables.sql` together** — they must stay in lockstep.

## How the upstream output is produced

```powershell
# in the vch-labdata-processing repo
python -m vch_labdata_processing.cli `
  --input-folder .\data\datafiles_receieved03232026_agvise `
  --output-folder .\outputs\manual_run_agvisedatadump_03232026 `
  --uploaded-by your_name
```

That writes (per the upstream README):

- `import_manifest.csv` — one row per source file with parser diagnostics
- `stg_disturbed_core_samples.csv` — denormalized disturbed-core rows
- `stg_bulk_density_samples.csv` — denormalized bulk-density rows
- (sampling points + field-ID review CSVs per the plan's canonical models)

## Files → RAW tables

| Upstream file (pattern)            | RAW table                  | Notes |
|------------------------------------|----------------------------|-------|
| `import_manifest*.csv`             | `RAW.IMPORT_MANIFEST`      | file-level audit |
| `*disturbed_core*.csv`             | `RAW.ENRICHED_LAB_SAMPLES` | `report_type = DISTURBED_CORE` |
| `*bulk_density*.csv`               | `RAW.ENRICHED_LAB_SAMPLES` | `report_type = BULK_DENSITY` |
| `*enriched*lab*sample*.csv`        | `RAW.ENRICHED_LAB_SAMPLES` | report type from a column |
| `*sampling*.csv`                   | `RAW.SAMPLING_POINTS`      | Master Soil Sheet points |
| `*field_id*review*.csv`            | `RAW.FIELD_ID_REVIEW`      | unresolved field IDs |

Routing lives in `ROUTES` in `python/snowpark/load_pipeline_outputs.py`.

## Lineage keys carried on every row (do NOT re-derive)

| Key                  | Meaning |
|----------------------|---------|
| `import_id`          | pipeline import/run id for the source file |
| `source_row_number`  | row position within the source file |
| `record_hash`        | SHA-256 of the parsed canonical row (row-level lineage / dedupe key in STAGING) |
| `source_file_sha256` | SHA-256 of the raw source-file **bytes** (file-level audit + the warehouse dedupe key) |

`source_file_sha256` is the stable, auditor-reproducible file hash and is what
`RAW.LOAD_BATCH` keys on for dedupe. `record_hash` is the row-level dedupe key
used by the `STG_*` views. (Per the upstream README, `record_hash` is not
stable across reruns if `import_id` changes — so STAGING dedupes within a load
generation, while LOAD_BATCH guarantees the same file bytes never double-load.)

## Enriched lab sample columns

Lineage: `import_id, source_row_number, record_hash, source_file_sha256`
Provenance: `source_lab_name, source_report_type, date_received, date_reported, account_number`
Identity: `lab_reference_number, lab_number, sample_field_id, sample_id, sample_type, depth_range`
Enrichment (matched against Master Soil Sheet): `canonical_farmer, canonical_operation, canonical_company, canonical_project, canonical_region, canonical_field_id, plss_section, plss_township, plss_range, latitude_decimal, longitude_decimal, soil_type, stratification, match_status, match_score, review_status`

Disturbed-core measures (`DC`): `organic_matter_pct (OM), total_carbon_pct (TC), cce_pct (CCE), toc_pct (TOC)`

Bulk-density measures (`BD`, ~25 cols): `core_length_in, core_diameter_in, core_volume_cm3, field_moist_weight_g, oven_dry_weight_g, gravel_weight_g, gravel_volume_cm3, fine_soil_weight_g, bulk_density_raw, bulk_density_cf, coarse_fragment_pct, inorganic_carbon_pct, om_loi_pct, moisture_pct`

DC and BD rows share one wide RAW table; the measure columns for the other type
are simply NULL.

## The PERIOD label is NOT upstream

The raw pipeline carries only `year_key`, **not** a baseline/treated flag. The
**baseline vs treated** distinction is an explicit **load-time label** captured
in `RAW.LOAD_BATCH` per source file. This is the agreed source-of-truth for
period; see `methodology.md`.

## Open items (reconcile when the real export lands)

- **Exact enriched-export filename(s) and column names** — pin to a specific
  pipeline run; update the table above + `raw_tables.sql`.
- **Period granularity** — currently per source file (LOAD_BATCH keys on file).
  If period must vary per project/field within a file, extend LOAD_BATCH to
  key on file × field.
- **`sample_type` / depth pooling** — whether `regular` vs `core` and `0-12`
  vs `3-15` are pooled or kept separate in the gain calc.
