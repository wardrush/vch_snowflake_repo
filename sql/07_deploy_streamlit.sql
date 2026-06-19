-- =====================================================================
-- VCH Snowflake — sql/07_deploy_streamlit.sql
-- ---------------------------------------------------------------------
-- Deploys the Streamlit-in-Snowflake app from staged files.
--
-- Prereqs:
--   PUT file://python/streamlit/vch_app.py      @REPORTS.GENERATED/streamlit/ OVERWRITE=TRUE AUTO_COMPRESS=FALSE;
--   PUT file://python/streamlit/environment.yml @REPORTS.GENERATED/streamlit/ OVERWRITE=TRUE AUTO_COMPRESS=FALSE;
-- (or any stage VCH_DEV can read). Run AFTER 06_deploy_procs.sql.
-- =====================================================================

USE ROLE VCH_DEV;
USE DATABASE VCH_CARBON;
USE SCHEMA REPORTS;

CREATE OR REPLACE STREAMLIT REPORTS.VCH_APP
  ROOT_LOCATION = '@VCH_CARBON.REPORTS.GENERATED/streamlit'
  MAIN_FILE = 'vch_app.py'
  QUERY_WAREHOUSE = VCH_WH
  COMMENT = 'VCH analyst self-serve: upload pipeline CSVs, set period, load, preview, generate report.';

-- Let analysts (and dev) open the app.
GRANT USAGE ON STREAMLIT REPORTS.VCH_APP TO ROLE VCH_ANALYST;

-- The app calls the load proc, which needs loader rights; the simplest
-- model is to let analysts who run the app also load. If you want to keep
-- loading separate, grant VCH_LOADER to the app's runner instead.
GRANT USAGE ON PROCEDURE RAW.LOAD_PIPELINE_OUTPUTS(STRING, STRING, STRING, STRING) TO ROLE VCH_ANALYST;
GRANT READ, WRITE ON STAGE RAW.PIPELINE_DROP TO ROLE VCH_ANALYST;

SHOW STREAMLITS IN SCHEMA REPORTS;
