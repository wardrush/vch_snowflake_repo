-- =====================================================================
-- VCH Snowflake — 04_analytics / toc_period_summary.sql
-- ---------------------------------------------------------------------
-- TOC summary statistics per operation × location × period.
-- Grain: one row per (operation, location, period). Disturbed-core rows
-- only (TOC lives on DC assays). Feeds carbon_gain_ci.
-- =====================================================================

USE ROLE VCH_DEV;
USE DATABASE VCH_CARBON;
USE SCHEMA ANALYTICS;

CREATE OR REPLACE VIEW ANALYTICS.TOC_PERIOD_SUMMARY
COMMENT = 'n, mean(TOC%), stddev(TOC%) per operation x location x period (disturbed-core assays).' AS
SELECT
    f.operation_key,
    o.operation,
    o.company,
    f.location_key,
    l.field_id,
    l.plss_section,
    l.plss_township,
    l.plss_range,
    f.period,                                  -- BASELINE | TREATED
    COUNT(f.toc_pct)                           AS n,
    AVG(f.toc_pct)                             AS mean_toc_pct,
    STDDEV_SAMP(f.toc_pct)                     AS stddev_toc_pct,
    MIN(f.toc_pct)                             AS min_toc_pct,
    MAX(f.toc_pct)                             AS max_toc_pct
FROM MARTS.FCT_LAB_SAMPLE f
LEFT JOIN MARTS.DIM_OPERATION o ON o.operation_key = f.operation_key
LEFT JOIN MARTS.DIM_LOCATION  l ON l.location_key  = f.location_key
WHERE f.report_type = 'DISTURBED_CORE'
  AND f.toc_pct IS NOT NULL
  AND f.period IS NOT NULL
GROUP BY
    f.operation_key, o.operation, o.company,
    f.location_key, l.field_id, l.plss_section, l.plss_township, l.plss_range,
    f.period;
