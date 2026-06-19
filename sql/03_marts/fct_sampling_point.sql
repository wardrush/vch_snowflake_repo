-- =====================================================================
-- VCH Snowflake — 03_marts / fct_sampling_point.sql
-- ---------------------------------------------------------------------
-- Grain: one row per Master Soil Sheet sampling point. FK to
-- dim_operation (via customer) and dim_location (via field_id).
-- =====================================================================

USE ROLE VCH_DEV;
USE DATABASE VCH_CARBON;
USE SCHEMA MARTS;

CREATE OR REPLACE VIEW MARTS.FCT_SAMPLING_POINT
COMMENT = 'Fact: one row per sampling point with acres, density, % of field + FKs.' AS
SELECT
    sp.record_hash                             AS sampling_point_key,
    sp.import_id,
    sp.source_row_number,
    sp.source_file_sha256,
    -- foreign keys
    MD5(
        COALESCE(UPPER(sp.customer), '') || '|' || '' || '|' || ''
    )                                          AS operation_key,
    MD5(UPPER(TRIM(sp.field_id)))              AS location_key,
    -- attributes
    sp.customer,
    sp.project,
    sp.region,
    sp.contract_start,
    sp.total_acres,
    sp.field_id,
    sp.plss_section,
    sp.plss_township,
    sp.plss_range,
    sp.latitude_decimal,
    sp.longitude_decimal,
    sp.soil_type,
    sp.stratification,
    sp.sample_density,
    sp.pct_of_field,
    sp.is_missing_geo,
    sp._load_id,
    sp._loaded_at
FROM STAGING.STG_SAMPLING_POINTS sp;
