-- =====================================================================
-- VCH Snowflake — 03_marts / dim_operation.sql
-- ---------------------------------------------------------------------
-- Operation dimension: distinct canonical farmer / operation / company
-- (+ project / region) drawn from the enriched lab samples and the
-- sampling points. Surrogate key is a deterministic MD5 so facts can
-- join without a sequence and the model stays fully rebuildable.
-- =====================================================================

USE ROLE VCH_DEV;
USE DATABASE VCH_CARBON;
USE SCHEMA MARTS;

CREATE OR REPLACE VIEW MARTS.DIM_OPERATION
COMMENT = 'Operation/grower dimension (canonical farmer, operation, company, project, region).' AS
WITH src AS (
    SELECT canonical_farmer, canonical_operation, canonical_company,
           canonical_project, canonical_region
    FROM STAGING.STG_LAB_SAMPLES
    WHERE COALESCE(canonical_operation, canonical_farmer, canonical_company) IS NOT NULL

    UNION
    -- sampling points carry customer/project/region; fold them in so an
    -- operation with points but no lab rows still gets a dimension row.
    SELECT NULL AS canonical_farmer,
           customer AS canonical_operation,
           NULL  AS canonical_company,
           project AS canonical_project,
           region  AS canonical_region
    FROM STAGING.STG_SAMPLING_POINTS
    WHERE customer IS NOT NULL
),
norm AS (
    SELECT
        NULLIF(TRIM(canonical_farmer), '')     AS farmer,
        NULLIF(TRIM(canonical_operation), '')  AS operation,
        NULLIF(TRIM(canonical_company), '')    AS company,
        NULLIF(TRIM(canonical_project), '')    AS project,
        NULLIF(TRIM(canonical_region), '')     AS region
    FROM src
)
SELECT
    MD5(
        COALESCE(UPPER(operation), '') || '|' ||
        COALESCE(UPPER(company),   '') || '|' ||
        COALESCE(UPPER(farmer),    '')
    )                                          AS operation_key,
    operation,
    company,
    farmer,
    -- a single operation may appear under multiple projects/regions;
    -- ANY_VALUE keeps the dim 1-row-per-operation, details live on facts.
    ANY_VALUE(project)                         AS project,
    ANY_VALUE(region)                          AS region
FROM norm
GROUP BY operation, company, farmer;
