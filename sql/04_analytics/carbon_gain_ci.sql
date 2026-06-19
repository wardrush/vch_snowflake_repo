-- =====================================================================
-- VCH Snowflake — 04_analytics / carbon_gain_ci.sql
-- ---------------------------------------------------------------------
-- Carbon gain = mean(TOC treated) - mean(TOC baseline), pivoted
-- baseline-vs-treated side by side, with Student's t confidence
-- intervals at 90% and 95%.
--
-- CI basis (MVP): two-sided t-CI on the TREATED mean (df = n_treated - 1),
-- reproducing the shape of ST1639_TOC_pivot.csv. A two-sample gain CI is
-- also computed (Welch) for the more defensible crediting figure; the
-- choice of headline is documented in docs/methodology.md.
-- =====================================================================

USE ROLE VCH_DEV;
USE DATABASE VCH_CARBON;
USE SCHEMA ANALYTICS;

CREATE OR REPLACE VIEW ANALYTICS.CARBON_GAIN_CI
COMMENT = 'Baseline vs treated TOC means, carbon gain, and t-distribution confidence intervals.' AS
WITH base AS (
    SELECT operation_key, operation, company, location_key, field_id,
           plss_section, plss_township, plss_range,
           n AS n_baseline, mean_toc_pct AS mean_baseline, stddev_toc_pct AS sd_baseline
    FROM ANALYTICS.TOC_PERIOD_SUMMARY
    WHERE period = 'BASELINE'
),
trt AS (
    SELECT operation_key, location_key,
           n AS n_treated, mean_toc_pct AS mean_treated, stddev_toc_pct AS sd_treated
    FROM ANALYTICS.TOC_PERIOD_SUMMARY
    WHERE period = 'TREATED'
),
joined AS (
    SELECT
        COALESCE(b.operation_key, t.operation_key)  AS operation_key,
        b.operation,
        b.company,
        COALESCE(b.location_key, t.location_key)     AS location_key,
        b.field_id,
        b.plss_section, b.plss_township, b.plss_range,
        b.n_baseline, b.mean_baseline, b.sd_baseline,
        t.n_treated,  t.mean_treated,  t.sd_treated
    FROM base b
    FULL OUTER JOIN trt t
      ON b.operation_key = t.operation_key
     AND b.location_key  = t.location_key
)
SELECT
    j.operation_key,
    j.operation,
    j.company,
    j.location_key,
    j.field_id,
    j.plss_section,
    j.plss_township,
    j.plss_range,
    -- group sizes / means
    j.n_baseline,
    j.mean_baseline,
    j.sd_baseline,
    j.n_treated,
    j.mean_treated,
    j.sd_treated,
    -- headline gain
    (j.mean_treated - j.mean_baseline)         AS carbon_gain_toc_pct,
    -- --- treated-mean CI (matches existing pivot) ---
    ANALYTICS.CI_HALFWIDTH(j.n_treated, j.sd_treated, 0.95) AS treated_ci95_halfwidth,
    (j.mean_treated - ANALYTICS.CI_HALFWIDTH(j.n_treated, j.sd_treated, 0.95)) AS treated_ci95_low,
    (j.mean_treated + ANALYTICS.CI_HALFWIDTH(j.n_treated, j.sd_treated, 0.95)) AS treated_ci95_high,
    ANALYTICS.CI_HALFWIDTH(j.n_treated, j.sd_treated, 0.90) AS treated_ci90_halfwidth,
    (j.mean_treated - ANALYTICS.CI_HALFWIDTH(j.n_treated, j.sd_treated, 0.90)) AS treated_ci90_low,
    (j.mean_treated + ANALYTICS.CI_HALFWIDTH(j.n_treated, j.sd_treated, 0.90)) AS treated_ci90_high,
    -- --- two-sample gain CI (Welch) — arguably more defensible ---
    --     SE_gain = sqrt(sd_t^2/n_t + sd_b^2/n_b)
    --     df via Welch–Satterthwaite
    CASE WHEN j.n_treated >= 2 AND j.n_baseline >= 2 THEN
        ANALYTICS.T_CRITICAL(
            POWER(j.sd_treated*j.sd_treated/j.n_treated + j.sd_baseline*j.sd_baseline/j.n_baseline, 2)
            / ( POWER(j.sd_treated*j.sd_treated/j.n_treated, 2)/(j.n_treated-1)
              + POWER(j.sd_baseline*j.sd_baseline/j.n_baseline, 2)/(j.n_baseline-1) ),
            0.95)
        * SQRT(j.sd_treated*j.sd_treated/j.n_treated + j.sd_baseline*j.sd_baseline/j.n_baseline)
    END                                        AS gain_ci95_halfwidth
FROM joined j;
