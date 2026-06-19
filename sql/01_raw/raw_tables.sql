-- =====================================================================
-- VCH Snowflake — 01_raw / raw_tables.sql
-- ---------------------------------------------------------------------
-- VARCHAR landing tables mirroring the four vch-labdata-processing
-- outputs. Faithful, string-typed, append-only. ALL casting/cleaning
-- happens later in STAGING — RAW preserves source bytes as text.
--
-- Every table carries:
--   _load_id    UUID of the load_pipeline_outputs proc invocation
--   _loaded_at  warehouse load timestamp
-- plus the pipeline's carried lineage keys (import_id, source_row_number,
-- record_hash, source_file_sha256) so rows trace to source bytes.
--
-- Idempotent (CREATE TABLE IF NOT EXISTS). Append-only thereafter.
--
-- NB: column lists are pinned to the canonical dataclasses described in
-- docs/upstream_contract.md. When the real enriched export is fixed,
-- reconcile column names there and here together.
-- =====================================================================

USE ROLE VCH_DEV;
USE DATABASE VCH_CARBON;
USE SCHEMA RAW;

-- ---------------------------------------------------------------------
-- 1) import_manifest — one row per processed source file.
--    Mirrors ImportManifestRecord / import_manifest.csv.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS RAW.IMPORT_MANIFEST (
    import_id            VARCHAR,
    source_file_name     VARCHAR,
    source_file_sha256   VARCHAR,
    parser_name          VARCHAR,
    parser_version       VARCHAR,
    source_report_type   VARCHAR,   -- DISTURBED_CORE | BULK_DENSITY
    status               VARCHAR,   -- ok | metadata_partial | row_skipped | error ...
    rows_parsed          VARCHAR,
    rows_written         VARCHAR,
    date_received        VARCHAR,
    date_reported        VARCHAR,
    account_number       VARCHAR,
    uploaded_by          VARCHAR,
    processed_at         VARCHAR,
    warnings_json        VARCHAR,   -- JSON array as text
    errors_json          VARCHAR,   -- JSON array as text
    -- load control
    _load_id             VARCHAR,
    _loaded_at           TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'RAW landing: file-level import manifest from vch-labdata-processing.';

-- ---------------------------------------------------------------------
-- 2) enriched_lab_samples — disturbed-core AND bulk-density rows in one
--    wide table, distinguished by source_report_type. Mirrors
--    EnrichedSampleCanonical over DisturbedCoreRecord + BulkDensityRecord.
--    DC measure columns are NULL for BD rows and vice versa.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS RAW.ENRICHED_LAB_SAMPLES (
    -- lineage keys (carried unchanged from the pipeline)
    import_id              VARCHAR,
    source_row_number      VARCHAR,
    record_hash            VARCHAR,
    source_file_sha256     VARCHAR,
    -- provenance
    source_lab_name        VARCHAR,
    source_report_type     VARCHAR,   -- DISTURBED_CORE | BULK_DENSITY
    date_received          VARCHAR,
    date_reported          VARCHAR,
    account_number         VARCHAR,
    -- sample identity
    lab_reference_number   VARCHAR,
    lab_number             VARCHAR,
    sample_field_id        VARCHAR,   -- normalized PLSS section-township-range
    sample_id              VARCHAR,
    sample_type            VARCHAR,   -- regular | core
    depth_range            VARCHAR,   -- e.g. 0-12, 3-15 (inches)
    -- enrichment (matched against Master Soil Sheet)
    canonical_farmer       VARCHAR,
    canonical_operation    VARCHAR,
    canonical_company      VARCHAR,
    canonical_project      VARCHAR,
    canonical_region       VARCHAR,
    canonical_field_id     VARCHAR,
    plss_section           VARCHAR,
    plss_township          VARCHAR,
    plss_range             VARCHAR,
    latitude_decimal       VARCHAR,
    longitude_decimal      VARCHAR,
    soil_type              VARCHAR,
    stratification         VARCHAR,
    match_status           VARCHAR,   -- matched | unmatched | review
    match_score            VARCHAR,
    review_status          VARCHAR,
    -- disturbed-core measures (DC)
    organic_matter_pct     VARCHAR,   -- OM
    total_carbon_pct       VARCHAR,   -- TC
    cce_pct                VARCHAR,   -- calcium carbonate equivalent
    toc_pct                VARCHAR,   -- total organic carbon (headline)
    -- bulk-density measures (BD, ~25 cols)
    core_length_in         VARCHAR,
    core_diameter_in       VARCHAR,
    core_volume_cm3        VARCHAR,
    field_moist_weight_g   VARCHAR,
    oven_dry_weight_g      VARCHAR,
    gravel_weight_g        VARCHAR,
    gravel_volume_cm3      VARCHAR,
    fine_soil_weight_g     VARCHAR,
    bulk_density_raw       VARCHAR,   -- g/cm3 uncorrected
    bulk_density_cf        VARCHAR,   -- coarse-fragment corrected g/cm3
    coarse_fragment_pct    VARCHAR,
    inorganic_carbon_pct   VARCHAR,
    om_loi_pct             VARCHAR,   -- organic matter by loss-on-ignition
    moisture_pct           VARCHAR,
    -- load control
    _load_id               VARCHAR,
    _loaded_at             TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'RAW landing: enriched lab samples (disturbed core + bulk density) with matched metadata + lineage.';

-- ---------------------------------------------------------------------
-- 3) sampling_points — Master Soil Sheet sampling points.
--    Mirrors WorkbookFieldPointCanonical / dummy_parsed_sampling_data.csv.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS RAW.SAMPLING_POINTS (
    import_id            VARCHAR,
    source_row_number    VARCHAR,
    record_hash          VARCHAR,
    source_file_sha256   VARCHAR,
    -- banner metadata
    customer             VARCHAR,
    project              VARCHAR,
    region               VARCHAR,
    contract_start       VARCHAR,
    total_acres          VARCHAR,
    -- field identity / PLSS
    field_id             VARCHAR,
    plss_section         VARCHAR,
    plss_township        VARCHAR,
    plss_range           VARCHAR,
    -- geolocation (DMS + decimal)
    latitude_dms         VARCHAR,
    longitude_dms        VARCHAR,
    latitude_decimal     VARCHAR,
    longitude_decimal    VARCHAR,
    -- stratification
    soil_type            VARCHAR,
    stratification       VARCHAR,
    sample_density       VARCHAR,
    pct_of_field         VARCHAR,
    -- load control
    _load_id             VARCHAR,
    _loaded_at           TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'RAW landing: Master Soil Sheet sampling points (banner + PLSS + geo + stratification).';

-- ---------------------------------------------------------------------
-- 4) field_id_review — unresolved field-IDs needing manual review.
--    Mirrors field_id_normalization_review.csv.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS RAW.FIELD_ID_REVIEW (
    import_id            VARCHAR,
    source_row_number    VARCHAR,
    source_file_sha256   VARCHAR,
    raw_field_id         VARCHAR,
    normalized_guess     VARCHAR,
    match_score          VARCHAR,
    candidates_json      VARCHAR,
    review_status        VARCHAR,
    reviewer_note        VARCHAR,
    -- load control
    _load_id             VARCHAR,
    _loaded_at           TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'RAW landing: field-ID normalization review queue (unresolved field IDs).';

SHOW TABLES IN SCHEMA RAW;
