-- =====================================================================
-- VCH Snowflake — 04_analytics / carbon_stock_massbasis.sql  (PHASE 2)
-- ---------------------------------------------------------------------
-- Converts TOC% to a MASS basis (tons organic carbon per acre) using the
-- bulk-density (BD) assays now archived alongside the disturbed-core (DC)
-- assays — the basis BCarbon credits on ("tC per acre-ft").
--
--   carbon stock (tC/acre) = TOC_fraction
--                          × bulk_density (g/cm3, CF-corrected)
--                          × depth (cm)
--                          × area unit conversion
--
-- Derivation of the constant (CF-corrected BD in g/cm3, depth in cm):
--   1 g/cm3 over 1 cm depth over 1 acre
--     = 1 (t/m3) × 0.01 m × 4046.86 m2  = 40.4686 t soil / acre·cm
--   × TOC_fraction (= TOC% / 100) = tC/acre per cm of depth.
-- So:  tC/acre = (TOC% / 100) × BD_cf × depth_cm × 40.4686
--
-- DC carries TOC%; BD carries bulk density + depth. They are matched on
-- operation × location × period × depth_range. Where a field lacks a BD
-- assay we fall back to a configurable default BD (see DEFAULT_BD below).
-- =====================================================================

USE ROLE VCH_DEV;
USE DATABASE VCH_CARBON;
USE SCHEMA ANALYTICS;

CREATE OR REPLACE VIEW ANALYTICS.CARBON_STOCK_MASSBASIS
COMMENT = 'Phase 2: TOC% x bulk density x depth -> tC/acre (mass-basis carbon stock).' AS
WITH dc AS (
    -- disturbed-core TOC, averaged per operation x location x period x depth
    SELECT
        operation_key, location_key, period, depth_range,
        AVG(toc_pct)                           AS mean_toc_pct,
        COUNT(toc_pct)                          AS n_toc
    FROM MARTS.FCT_LAB_SAMPLE
    WHERE report_type = 'DISTURBED_CORE'
      AND toc_pct IS NOT NULL
      AND period IS NOT NULL
    GROUP BY operation_key, location_key, period, depth_range
),
bd AS (
    -- bulk density (CF-corrected preferred) + depth, same grain
    SELECT
        operation_key, location_key, period, depth_range,
        AVG(COALESCE(bulk_density_cf, bulk_density_raw)) AS mean_bd,
        -- depth in inches parsed from depth_range like '0-12' / '3-15'
        AVG(
            TRY_TO_DOUBLE(SPLIT_PART(depth_range, '-', 2))
          - TRY_TO_DOUBLE(SPLIT_PART(depth_range, '-', 1))
        )                                       AS depth_in
    FROM MARTS.FCT_LAB_SAMPLE
    WHERE report_type = 'BULK_DENSITY'
      AND COALESCE(bulk_density_cf, bulk_density_raw) IS NOT NULL
      AND period IS NOT NULL
    GROUP BY operation_key, location_key, period, depth_range
)
SELECT
    dc.operation_key,
    o.operation,
    dc.location_key,
    l.field_id,
    dc.period,
    dc.depth_range,
    dc.mean_toc_pct,
    dc.n_toc,
    COALESCE(bd.mean_bd, 1.30)                  AS bulk_density_used,   -- DEFAULT_BD = 1.30 g/cm3 if no BD assay
    (bd.mean_bd IS NULL)                        AS used_default_bd,
    -- depth in cm: parsed BD depth, else parsed from the DC depth_range, else 30.48 cm (12 in)
    COALESCE(
        bd.depth_in * 2.54,
        (TRY_TO_DOUBLE(SPLIT_PART(dc.depth_range, '-', 2))
       - TRY_TO_DOUBLE(SPLIT_PART(dc.depth_range, '-', 1))) * 2.54,
        30.48
    )                                           AS depth_cm,
    -- mass-basis carbon stock, tC/acre
    (dc.mean_toc_pct / 100.0)
        * COALESCE(bd.mean_bd, 1.30)
        * COALESCE(
            bd.depth_in * 2.54,
            (TRY_TO_DOUBLE(SPLIT_PART(dc.depth_range, '-', 2))
           - TRY_TO_DOUBLE(SPLIT_PART(dc.depth_range, '-', 1))) * 2.54,
            30.48)
        * 40.4686                               AS carbon_stock_tc_per_acre
FROM dc
LEFT JOIN bd
       ON bd.operation_key = dc.operation_key
      AND bd.location_key  = dc.location_key
      AND bd.period        = dc.period
      AND bd.depth_range   = dc.depth_range
LEFT JOIN MARTS.DIM_OPERATION o ON o.operation_key = dc.operation_key
LEFT JOIN MARTS.DIM_LOCATION  l ON l.location_key  = dc.location_key;
