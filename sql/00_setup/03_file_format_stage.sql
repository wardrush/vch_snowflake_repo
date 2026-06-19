-- =====================================================================
-- VCH Snowflake — 00_setup / 03_file_format_stage.sql
-- ---------------------------------------------------------------------
-- CSV file format + internal stage where the vch-labdata-processing
-- output CSVs are dropped (PUT) before loading into RAW.
--
-- Idempotent. Run AFTER 01_database_warehouse.sql and 02_roles_grants.sql.
-- =====================================================================

USE ROLE SYSADMIN;
USE DATABASE VCH_CARBON;
USE SCHEMA RAW;

-- ---------------------------------------------------------------------
-- CSV file format matching the pipeline's output:
--   header row present, comma-delimited, double-quote text qualifier,
--   empty string => NULL, embedded newlines tolerated inside quotes.
-- Everything lands as VARCHAR in RAW, so we keep parsing permissive.
-- ---------------------------------------------------------------------
CREATE FILE FORMAT IF NOT EXISTS RAW.CSV_PIPELINE
  TYPE = CSV
  PARSE_HEADER = TRUE
  FIELD_DELIMITER = ','
  FIELD_OPTIONALLY_ENCLOSED_BY = '"'
  SKIP_BLANK_LINES = TRUE
  TRIM_SPACE = FALSE
  EMPTY_FIELD_AS_NULL = TRUE
  NULL_IF = ('', 'NULL', 'null', 'NaN', 'nan')
  ENCODING = 'UTF8'
  ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE
  REPLACE_INVALID_CHARACTERS = TRUE
  COMMENT = 'CSV format for vch-labdata-processing staging outputs.';

-- ---------------------------------------------------------------------
-- Internal named stage: analysts/loaders PUT pipeline CSVs here, then
-- the load proc COPY INTOs the RAW tables. SSE encryption (Snowflake
-- managed) so files at rest are encrypted.
-- ---------------------------------------------------------------------
CREATE STAGE IF NOT EXISTS RAW.PIPELINE_DROP
  FILE_FORMAT = RAW.CSV_PIPELINE
  ENCRYPTION = (TYPE = 'SNOWFLAKE_SSE')
  DIRECTORY = (ENABLE = TRUE)
  COMMENT = 'Drop zone for vch-labdata-processing output CSVs (manual PUT today, Snowpipe later).';

-- ---------------------------------------------------------------------
-- Stage where generated Spreadsheet02 .xlsx workbooks are written.
-- ---------------------------------------------------------------------
USE SCHEMA REPORTS;
CREATE STAGE IF NOT EXISTS REPORTS.GENERATED
  ENCRYPTION = (TYPE = 'SNOWFLAKE_SSE')
  DIRECTORY = (ENABLE = TRUE)
  COMMENT = 'Generated Carbon Baseline and Gains workbooks (.xlsx).';

-- ---------------------------------------------------------------------
-- Grants that depend on the objects above existing.
-- ---------------------------------------------------------------------
USE ROLE SECURITYADMIN;

-- Loader: use the format + read/write the drop stage.
GRANT USAGE ON FILE FORMAT VCH_CARBON.RAW.CSV_PIPELINE TO ROLE VCH_LOADER;
GRANT READ, WRITE ON STAGE VCH_CARBON.RAW.PIPELINE_DROP TO ROLE VCH_LOADER;

-- Dev: everything.
GRANT USAGE ON FILE FORMAT VCH_CARBON.RAW.CSV_PIPELINE   TO ROLE VCH_DEV;
GRANT READ, WRITE ON STAGE VCH_CARBON.RAW.PIPELINE_DROP   TO ROLE VCH_DEV;
GRANT READ, WRITE ON STAGE VCH_CARBON.REPORTS.GENERATED   TO ROLE VCH_DEV;

-- Analyst: read generated reports so they can download workbooks.
GRANT READ ON STAGE VCH_CARBON.REPORTS.GENERATED TO ROLE VCH_ANALYST;

SHOW STAGES IN DATABASE VCH_CARBON;
