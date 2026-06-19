-- =====================================================================
-- VCH Snowflake — sql/06_deploy_procs.sql
-- ---------------------------------------------------------------------
-- Registers the Snowpark Python stored procedures from python/snowpark/.
--
-- Two ways to deploy:
--   A) Inline (this file) — paste the handler bodies, good for a quick
--      stand-up from SQL only.
--   B) From a stage — PUT the .py files to a stage and reference IMPORTS
--      (preferred for real CI; keeps SQL and Python in their own files).
--
-- This file uses option B and expects the .py files to be PUT to
-- @RAW.PIPELINE_DROP/procs/ (or any stage VCH_DEV can read). Adjust the
-- IMPORTS paths if you stage them elsewhere.
--
-- Run AFTER all object DDL (00_setup .. 05_reports) so the referenced
-- tables/views/stages exist.
-- =====================================================================

USE ROLE VCH_DEV;
USE DATABASE VCH_CARBON;

-- ---------------------------------------------------------------------
-- Stage the python modules first (run from SnowSQL/snow CLI, not in-sheet):
--   PUT file://python/snowpark/load_pipeline_outputs.py @RAW.PIPELINE_DROP/procs/ OVERWRITE=TRUE AUTO_COMPRESS=FALSE;
--   PUT file://python/snowpark/gen_spreadsheet02.py     @RAW.PIPELINE_DROP/procs/ OVERWRITE=TRUE AUTO_COMPRESS=FALSE;
-- ---------------------------------------------------------------------

-- ---------------------------------------------------------------------
-- RAW.LOAD_PIPELINE_OUTPUTS — ingest staged CSVs + write LOAD_BATCH.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE RAW.LOAD_PIPELINE_OUTPUTS(
    PERIOD_LABEL STRING,
    UPLOADED_BY  STRING,
    PERIOD_YEAR  STRING DEFAULT NULL,
    NOTE         STRING DEFAULT NULL
)
RETURNS STRING
LANGUAGE PYTHON
RUNTIME_VERSION = '3.10'
PACKAGES = ('snowflake-snowpark-python')
IMPORTS = ('@RAW.PIPELINE_DROP/procs/load_pipeline_outputs.py')
HANDLER = 'load_pipeline_outputs.main'
EXECUTE AS CALLER
COMMENT = 'Load vch-labdata-processing CSVs from @RAW.PIPELINE_DROP into RAW + LOAD_BATCH (period label, sha256 dedupe).';

GRANT USAGE ON PROCEDURE RAW.LOAD_PIPELINE_OUTPUTS(STRING, STRING, STRING, STRING) TO ROLE VCH_LOADER;

-- ---------------------------------------------------------------------
-- REPORTS.GEN_SPREADSHEET02 — render Carbon Baseline & Gains .xlsx.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE REPORTS.GEN_SPREADSHEET02(
    PROJECT   STRING DEFAULT NULL,
    REGION    STRING DEFAULT NULL,
    OPERATION STRING DEFAULT NULL
)
RETURNS STRING
LANGUAGE PYTHON
RUNTIME_VERSION = '3.10'
PACKAGES = ('snowflake-snowpark-python', 'openpyxl', 'pandas')
IMPORTS = ('@RAW.PIPELINE_DROP/procs/gen_spreadsheet02.py')
HANDLER = 'gen_spreadsheet02.main'
EXECUTE AS CALLER
COMMENT = 'Build the Carbon Baseline and Gains (Spreadsheet02) .xlsx into @REPORTS.GENERATED.';

GRANT USAGE ON PROCEDURE REPORTS.GEN_SPREADSHEET02(STRING, STRING, STRING) TO ROLE VCH_ANALYST;

SHOW PROCEDURES LIKE '%' IN DATABASE VCH_CARBON;
