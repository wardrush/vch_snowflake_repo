-- =====================================================================
-- VCH Snowflake — 00_setup / 01_database_warehouse.sql
-- ---------------------------------------------------------------------
-- Creates the database, compute warehouse, and the five medallion
-- schemas. Idempotent: safe to re-run on a clean or existing account.
--
-- Run as a role that can create databases/warehouses (e.g. SYSADMIN).
-- Run order: this file FIRST, then 02_roles_grants.sql, then
-- 03_file_format_stage.sql.
-- =====================================================================

-- Use a role with create privileges. Adjust if your account differs.
USE ROLE SYSADMIN;

-- ---------------------------------------------------------------------
-- Database: single database, medallion layers expressed as schemas.
-- ---------------------------------------------------------------------
CREATE DATABASE IF NOT EXISTS VCH_CARBON
  COMMENT = 'Veteran''s Carbon Holdings collaborative carbon-crediting warehouse';

USE DATABASE VCH_CARBON;

-- ---------------------------------------------------------------------
-- Compute: a single XS warehouse is plenty for a few analysts + loads.
-- Auto-suspend keeps it cheap; auto-resume keeps it hands-off.
-- ---------------------------------------------------------------------
CREATE WAREHOUSE IF NOT EXISTS VCH_WH
  WAREHOUSE_SIZE = 'XSMALL'
  AUTO_SUSPEND = 60
  AUTO_RESUME = TRUE
  INITIALLY_SUSPENDED = TRUE
  COMMENT = 'VCH carbon warehouse compute (loads, transforms, reports)';

-- ---------------------------------------------------------------------
-- Medallion schemas. Each layer == one schema (see docs/architecture).
--   RAW       faithful, string-typed, append-only load of pipeline CSVs
--   STAGING   typed/cleaned/deduped views; attaches PERIOD label
--   MARTS     dimensional model (dim_* / fct_*)
--   ANALYTICS TOC summaries, carbon gain + confidence intervals
--   REPORTS   Spreadsheet02 view + generated .xlsx stage
-- ---------------------------------------------------------------------
CREATE SCHEMA IF NOT EXISTS VCH_CARBON.RAW
  COMMENT = 'Faithful string-typed landing of vch-labdata-processing output. Append-only archive.';

CREATE SCHEMA IF NOT EXISTS VCH_CARBON.STAGING
  COMMENT = 'Typed/cleaned/deduped views over RAW; attaches load-time PERIOD label.';

CREATE SCHEMA IF NOT EXISTS VCH_CARBON.MARTS
  COMMENT = 'Dimensional model: dim_operation, dim_location, fct_lab_sample, fct_sampling_point.';

CREATE SCHEMA IF NOT EXISTS VCH_CARBON.ANALYTICS
  COMMENT = 'TOC period summaries, carbon gain and confidence intervals, mass-basis stock.';

CREATE SCHEMA IF NOT EXISTS VCH_CARBON.REPORTS
  COMMENT = 'Carbon Baseline and Gains (Spreadsheet02) report views + generated workbooks.';

-- Drop the default PUBLIC schema noise is optional; we leave it untouched.

SHOW SCHEMAS IN DATABASE VCH_CARBON;
