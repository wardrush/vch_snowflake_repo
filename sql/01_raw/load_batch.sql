-- =====================================================================
-- VCH Snowflake — 01_raw / load_batch.sql
-- ---------------------------------------------------------------------
-- RAW.LOAD_BATCH is the authoritative source of the PERIOD label
-- (baseline | treated). The raw pipeline only carries year_key, not a
-- baseline/treated flag, so the period is an explicit LOAD-TIME label
-- captured here, one row per source file per load.
--
-- The sha256 column is what makes re-dropping a file idempotent: the
-- load proc checks LOAD_BATCH for an existing source_file_sha256 before
-- COPY INTO, so the same bytes never double-load (mirrors the pipeline's
-- own dedupe).
--
-- Idempotent table create. Rows are appended by load_pipeline_outputs.
-- =====================================================================

USE ROLE VCH_DEV;
USE DATABASE VCH_CARBON;
USE SCHEMA RAW;

CREATE TABLE IF NOT EXISTS RAW.LOAD_BATCH (
    load_id              VARCHAR        DEFAULT UUID_STRING(),  -- one per file load
    source_file_name     VARCHAR,
    source_file_sha256   VARCHAR        NOT NULL,               -- dedupe key
    import_id            VARCHAR,                               -- pipeline import id for this file
    period_label         VARCHAR        NOT NULL,               -- BASELINE | TREATED
    period_year          VARCHAR,                               -- optional year_key from pipeline
    target_table         VARCHAR,                               -- which RAW table received the rows
    rows_loaded          NUMBER,
    uploaded_by          VARCHAR,
    loaded_at            TIMESTAMP_NTZ  DEFAULT CURRENT_TIMESTAMP(),
    note                 VARCHAR,
    CONSTRAINT pk_load_batch PRIMARY KEY (load_id)
)
COMMENT = 'Per-file load control: PERIOD label (baseline/treated), uploader, sha256 dedupe key, row count.';

-- Helper view: latest period label per source file (a file should map to
-- exactly one period; if it was reloaded, the most recent label wins).
CREATE OR REPLACE VIEW RAW.LOAD_BATCH_CURRENT
COMMENT = 'Most recent period label per source_file_sha256.' AS
SELECT *
FROM (
    SELECT
        lb.*,
        ROW_NUMBER() OVER (
            PARTITION BY source_file_sha256
            ORDER BY loaded_at DESC, load_id DESC
        ) AS _rn
    FROM RAW.LOAD_BATCH lb
)
WHERE _rn = 1;

SHOW TABLES LIKE 'LOAD_BATCH' IN SCHEMA RAW;
