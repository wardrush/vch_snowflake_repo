-- =====================================================================
-- VCH Snowflake — 03_marts / dim_location.sql
-- ---------------------------------------------------------------------
-- Location dimension keyed on the normalized PLSS field id
-- (section-township-range), carrying PLSS parts + representative
-- lat/long. Sourced from sampling points (authoritative geo) with a
-- fallback to lab-sample geo for field ids that lack a Master Soil
-- Sheet point.
-- =====================================================================

USE ROLE VCH_DEV;
USE DATABASE VCH_CARBON;
USE SCHEMA MARTS;

CREATE OR REPLACE VIEW MARTS.DIM_LOCATION
COMMENT = 'Location dimension: PLSS parts (section-township-range) + representative lat/long + soil type.' AS
WITH points AS (
    SELECT
        field_id,
        plss_section, plss_township, plss_range,
        latitude_decimal, longitude_decimal,
        soil_type, stratification
    FROM STAGING.STG_SAMPLING_POINTS
    WHERE field_id IS NOT NULL
),
lab AS (
    -- fallback geo from lab rows for field ids without a sampling point
    SELECT
        canonical_field_id AS field_id,
        plss_section, plss_township, plss_range,
        latitude_decimal, longitude_decimal,
        soil_type, stratification
    FROM STAGING.STG_LAB_SAMPLES
    WHERE canonical_field_id IS NOT NULL
),
unioned AS (
    SELECT *, 1 AS src_priority FROM points
    UNION ALL
    SELECT *, 2 AS src_priority FROM lab
),
ranked AS (
    SELECT
        u.*,
        ROW_NUMBER() OVER (
            PARTITION BY UPPER(TRIM(field_id))
            ORDER BY src_priority,
                     IFF(latitude_decimal IS NOT NULL, 0, 1)
        ) AS _rn
    FROM unioned u
)
SELECT
    MD5(UPPER(TRIM(field_id)))                 AS location_key,
    field_id,
    plss_section,
    plss_township,
    plss_range,
    latitude_decimal,
    longitude_decimal,
    soil_type,
    stratification
FROM ranked
WHERE _rn = 1;
