-- =====================================================================
-- VCH Snowflake — sql/run_all.sql
-- ---------------------------------------------------------------------
-- Convenience: run every DDL script in order for a clean rebuild.
-- Use with SnowSQL:  snowsql -f sql/run_all.sql
-- (!source paths are relative to where snowsql is invoked — run from repo root.)
--
-- Does NOT stage the Python files; run the PUT/snow stage copy commands
-- and 06_deploy_procs.sql / 07_deploy_streamlit.sql afterwards (see runbook).
-- =====================================================================

!source sql/00_setup/01_database_warehouse.sql
!source sql/00_setup/02_roles_grants.sql
!source sql/00_setup/03_file_format_stage.sql
!source sql/01_raw/raw_tables.sql
!source sql/01_raw/load_batch.sql
!source sql/02_staging/stg_lab_samples.sql
!source sql/02_staging/stg_sampling_points.sql
!source sql/03_marts/dim_operation.sql
!source sql/03_marts/dim_location.sql
!source sql/03_marts/fct_lab_sample.sql
!source sql/03_marts/fct_sampling_point.sql
!source sql/04_analytics/00_ci_udf.sql
!source sql/04_analytics/toc_period_summary.sql
!source sql/04_analytics/carbon_gain_ci.sql
!source sql/04_analytics/carbon_stock_massbasis.sql
!source sql/05_reports/rpt_carbon_baseline_gains.sql
