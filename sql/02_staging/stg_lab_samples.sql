-- =====================================================================
-- VCH Snowflake — 02_staging / stg_lab_samples.sql
-- ---------------------------------------------------------------------
-- Typed/cleaned view over RAW.ENRICHED_LAB_SAMPLES.
--   * casts VARCHAR landing columns to typed measures
--   * dedupes on record_hash (keep most recently loaded)
--   * joins the load-time PERIOD label from RAW.LOAD_BATCH via sha256
--   * surfaces bad/unmatched rows via flags instead of dropping them
--
-- Corrections live here (and downstream), never by mutating RAW.
-- =====================================================================

USE ROLE VCH_DEV;
USE DATABASE VCH_CARBON;
USE SCHEMA STAGING;

CREATE OR REPLACE VIEW STAGING.STG_LAB_SAMPLES
COMMENT = 'Typed, deduped lab samples (DC+BD) with load-time PERIOD label and quality flags.' AS
WITH deduped AS (
    -- record_hash uniquely identifies a parsed row; if the same hash was
    -- loaded more than once keep the latest physical load.
    SELECT
        s.*,
        ROW_NUMBER() OVER (
            PARTITION BY s.record_hash
            ORDER BY s._loaded_at DESC
        ) AS _rn
    FROM RAW.ENRICHED_LAB_SAMPLES s
    WHERE s.record_hash IS NOT NULL
),
period AS (
    SELECT source_file_sha256, period_label, period_year, uploaded_by
    FROM RAW.LOAD_BATCH_CURRENT
)
SELECT
    -- lineage
    d.import_id,
    TRY_TO_NUMBER(d.source_row_number)          AS source_row_number,
    d.record_hash,
    d.source_file_sha256,
    -- period (load-time label)
    UPPER(p.period_label)                        AS period,
    p.period_year,
    p.uploaded_by                                AS loaded_by,
    -- provenance
    d.source_lab_name,
    UPPER(d.source_report_type)                  AS report_type,   -- DISTURBED_CORE | BULK_DENSITY
    TRY_TO_DATE(d.date_received)                 AS date_received,
    TRY_TO_DATE(d.date_reported)                 AS date_reported,
    d.account_number,
    -- identity
    d.lab_reference_number,
    d.lab_number,
    d.sample_field_id,
    d.sample_id,
    LOWER(NULLIF(TRIM(d.sample_type), ''))       AS sample_type,
    NULLIF(TRIM(d.depth_range), '')              AS depth_range,
    -- enrichment (canonical / matched)
    d.canonical_farmer,
    d.canonical_operation,
    d.canonical_company,
    d.canonical_project,
    d.canonical_region,
    d.canonical_field_id,
    d.plss_section,
    d.plss_township,
    d.plss_range,
    TRY_TO_DOUBLE(d.latitude_decimal)            AS latitude_decimal,
    TRY_TO_DOUBLE(d.longitude_decimal)           AS longitude_decimal,
    d.soil_type,
    d.stratification,
    LOWER(NULLIF(TRIM(d.match_status), ''))      AS match_status,
    TRY_TO_DOUBLE(d.match_score)                 AS match_score,
    LOWER(NULLIF(TRIM(d.review_status), ''))     AS review_status,
    -- disturbed-core measures
    TRY_TO_DOUBLE(d.organic_matter_pct)          AS organic_matter_pct,
    TRY_TO_DOUBLE(d.total_carbon_pct)            AS total_carbon_pct,
    TRY_TO_DOUBLE(d.cce_pct)                     AS cce_pct,
    TRY_TO_DOUBLE(d.toc_pct)                     AS toc_pct,
    -- bulk-density measures
    TRY_TO_DOUBLE(d.core_length_in)              AS core_length_in,
    TRY_TO_DOUBLE(d.core_diameter_in)            AS core_diameter_in,
    TRY_TO_DOUBLE(d.core_volume_cm3)             AS core_volume_cm3,
    TRY_TO_DOUBLE(d.field_moist_weight_g)        AS field_moist_weight_g,
    TRY_TO_DOUBLE(d.oven_dry_weight_g)           AS oven_dry_weight_g,
    TRY_TO_DOUBLE(d.gravel_weight_g)             AS gravel_weight_g,
    TRY_TO_DOUBLE(d.gravel_volume_cm3)           AS gravel_volume_cm3,
    TRY_TO_DOUBLE(d.fine_soil_weight_g)          AS fine_soil_weight_g,
    TRY_TO_DOUBLE(d.bulk_density_raw)            AS bulk_density_raw,
    TRY_TO_DOUBLE(d.bulk_density_cf)             AS bulk_density_cf,
    TRY_TO_DOUBLE(d.coarse_fragment_pct)         AS coarse_fragment_pct,
    TRY_TO_DOUBLE(d.inorganic_carbon_pct)        AS inorganic_carbon_pct,
    TRY_TO_DOUBLE(d.om_loi_pct)                  AS om_loi_pct,
    TRY_TO_DOUBLE(d.moisture_pct)                AS moisture_pct,
    -- quality flags (surface, don't drop)
    (p.period_label IS NULL)                                          AS is_missing_period,
    (LOWER(d.match_status) <> 'matched' OR d.match_status IS NULL)    AS is_unmatched,
    (UPPER(d.source_report_type) = 'DISTURBED_CORE'
        AND TRY_TO_DOUBLE(d.toc_pct) IS NULL)                         AS is_missing_toc,
    d._load_id,
    d._loaded_at
FROM deduped d
LEFT JOIN period p
       ON p.source_file_sha256 = d.source_file_sha256
WHERE d._rn = 1;
