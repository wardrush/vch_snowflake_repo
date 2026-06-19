-- =====================================================================
-- VCH Snowflake — 03_marts / fct_lab_sample.sql
-- ---------------------------------------------------------------------
-- Grain: one row per lab assay (per record_hash). Disturbed-core and
-- bulk-density assays coexist here, distinguished by report_type. Carries
-- the PERIOD label and foreign keys to dim_operation / dim_location.
-- =====================================================================

USE ROLE VCH_DEV;
USE DATABASE VCH_CARBON;
USE SCHEMA MARTS;

CREATE OR REPLACE VIEW MARTS.FCT_LAB_SAMPLE
COMMENT = 'Fact: one row per lab assay (DC or BD). Measures + period + FKs to operation/location.' AS
SELECT
    -- degenerate / lineage keys
    s.record_hash                              AS lab_sample_key,
    s.import_id,
    s.source_row_number,
    s.source_file_sha256,
    -- foreign keys
    MD5(
        COALESCE(UPPER(s.canonical_operation), '') || '|' ||
        COALESCE(UPPER(s.canonical_company),   '') || '|' ||
        COALESCE(UPPER(s.canonical_farmer),    '')
    )                                          AS operation_key,
    MD5(UPPER(TRIM(s.canonical_field_id)))     AS location_key,
    -- classification
    s.report_type,                             -- DISTURBED_CORE | BULK_DENSITY
    s.period,                                  -- BASELINE | TREATED
    s.period_year,
    s.sample_type,
    s.depth_range,
    -- identity / provenance
    s.lab_reference_number,
    s.lab_number,
    s.sample_field_id,
    s.sample_id,
    s.canonical_field_id,
    s.date_received,
    s.date_reported,
    s.account_number,
    -- disturbed-core measures
    s.organic_matter_pct,
    s.total_carbon_pct,
    s.cce_pct,
    s.toc_pct,
    -- bulk-density measures
    s.core_length_in,
    s.core_diameter_in,
    s.core_volume_cm3,
    s.field_moist_weight_g,
    s.oven_dry_weight_g,
    s.gravel_weight_g,
    s.gravel_volume_cm3,
    s.fine_soil_weight_g,
    s.bulk_density_raw,
    s.bulk_density_cf,
    s.coarse_fragment_pct,
    s.inorganic_carbon_pct,
    s.om_loi_pct,
    s.moisture_pct,
    -- match / quality
    s.match_status,
    s.match_score,
    s.review_status,
    s.is_missing_period,
    s.is_unmatched,
    s.is_missing_toc,
    s._load_id,
    s._loaded_at
FROM STAGING.STG_LAB_SAMPLES s;
