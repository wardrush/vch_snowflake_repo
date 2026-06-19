-- =====================================================================
-- VCH Snowflake — 02_staging / stg_sampling_points.sql
-- ---------------------------------------------------------------------
-- Typed/cleaned view over RAW.SAMPLING_POINTS (Master Soil Sheet).
--   * casts acres/geo/density to numerics
--   * dedupes on record_hash (latest load wins)
--   * surfaces missing geo as a flag
-- =====================================================================

USE ROLE VCH_DEV;
USE DATABASE VCH_CARBON;
USE SCHEMA STAGING;

CREATE OR REPLACE VIEW STAGING.STG_SAMPLING_POINTS
COMMENT = 'Typed, deduped sampling points from the Master Soil Sheet.' AS
WITH deduped AS (
    SELECT
        sp.*,
        ROW_NUMBER() OVER (
            PARTITION BY sp.record_hash
            ORDER BY sp._loaded_at DESC
        ) AS _rn
    FROM RAW.SAMPLING_POINTS sp
    WHERE sp.record_hash IS NOT NULL
)
SELECT
    d.import_id,
    TRY_TO_NUMBER(d.source_row_number)       AS source_row_number,
    d.record_hash,
    d.source_file_sha256,
    -- banner
    d.customer,
    d.project,
    d.region,
    TRY_TO_DATE(d.contract_start)            AS contract_start,
    TRY_TO_DOUBLE(d.total_acres)             AS total_acres,
    -- field identity / PLSS
    d.field_id,
    d.plss_section,
    d.plss_township,
    d.plss_range,
    -- geo
    d.latitude_dms,
    d.longitude_dms,
    TRY_TO_DOUBLE(d.latitude_decimal)        AS latitude_decimal,
    TRY_TO_DOUBLE(d.longitude_decimal)       AS longitude_decimal,
    -- stratification
    d.soil_type,
    d.stratification,
    TRY_TO_DOUBLE(d.sample_density)          AS sample_density,
    TRY_TO_DOUBLE(d.pct_of_field)            AS pct_of_field,
    -- quality flags
    (TRY_TO_DOUBLE(d.latitude_decimal) IS NULL
        OR TRY_TO_DOUBLE(d.longitude_decimal) IS NULL) AS is_missing_geo,
    d._load_id,
    d._loaded_at
FROM deduped d
WHERE d._rn = 1;
