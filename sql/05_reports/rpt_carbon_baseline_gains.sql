-- =====================================================================
-- VCH Snowflake — 05_reports / rpt_carbon_baseline_gains.sql
-- ---------------------------------------------------------------------
-- Shapes ANALYTICS.CARBON_GAIN_CI into the column layout of the
-- "Carbon Baseline and Gains" workbook (Spreadsheet02) that VCH submits
-- to BCarbon. gen_spreadsheet02.py reads this view and formats it into
-- an .xlsx in @REPORTS.GENERATED.
--
-- Column order/labels here are the report contract — keep stable.
-- =====================================================================

USE ROLE VCH_DEV;
USE DATABASE VCH_CARBON;
USE SCHEMA REPORTS;

CREATE OR REPLACE VIEW REPORTS.RPT_CARBON_BASELINE_GAINS
COMMENT = 'Carbon Baseline and Gains (Spreadsheet02) report shape: one row per operation x field.' AS
SELECT
    g.operation                                AS "Operation",
    g.company                                  AS "Company",
    g.field_id                                 AS "Field ID",
    g.plss_section                             AS "Section",
    g.plss_township                            AS "Township",
    g.plss_range                               AS "Range",
    g.n_baseline                               AS "Baseline n",
    ROUND(g.mean_baseline, 4)                  AS "Baseline Mean TOC %",
    ROUND(g.sd_baseline, 4)                    AS "Baseline Std Dev",
    g.n_treated                                AS "Treated n",
    ROUND(g.mean_treated, 4)                   AS "Treated Mean TOC %",
    ROUND(g.sd_treated, 4)                     AS "Treated Std Dev",
    ROUND(g.carbon_gain_toc_pct, 4)            AS "Carbon Gain (TOC %)",
    ROUND(g.treated_ci95_halfwidth, 4)         AS "Treated 95% CI +/-",
    ROUND(g.treated_ci95_low, 4)               AS "Treated 95% CI Low",
    ROUND(g.treated_ci95_high, 4)              AS "Treated 95% CI High",
    ROUND(g.treated_ci90_halfwidth, 4)         AS "Treated 90% CI +/-",
    ROUND(g.gain_ci95_halfwidth, 4)            AS "Gain 95% CI +/- (Welch)"
FROM ANALYTICS.CARBON_GAIN_CI g
ORDER BY g.operation, g.field_id;

GRANT SELECT ON VIEW REPORTS.RPT_CARBON_BASELINE_GAINS TO ROLE VCH_ANALYST;
