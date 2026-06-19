-- =====================================================================
-- VCH Snowflake — 04_analytics / 00_ci_udf.sql
-- ---------------------------------------------------------------------
-- Registers the Student's t critical-value + CI half-width UDFs as
-- inline Python UDFs. Snowflake SQL has no inverse-t, so we compute it
-- from the regularized incomplete beta function and invert by bisection.
--
-- This inline registration is the deployable mirror of
-- python/snowpark/ci_udf.py — keep the two in sync. Run BEFORE the other
-- 04_analytics scripts, which call ANALYTICS.T_CRITICAL / CI_HALFWIDTH.
-- =====================================================================

USE ROLE VCH_DEV;
USE DATABASE VCH_CARBON;
USE SCHEMA ANALYTICS;

-- Two-sided Student's t critical value t*(df, confidence).
CREATE OR REPLACE FUNCTION ANALYTICS.T_CRITICAL(DF DOUBLE, CONFIDENCE DOUBLE)
RETURNS DOUBLE
LANGUAGE PYTHON
RUNTIME_VERSION = '3.10'
HANDLER = 'handler'
COMMENT = 'Two-sided Student t critical value via regularized incomplete beta + bisection.'
AS $$
import math

def _betacf(a, b, x):
    MAXIT, EPS, FPMIN = 200, 3.0e-12, 1.0e-300
    qab, qap, qam = a + b, a + 1.0, a - 1.0
    c = 1.0
    d = 1.0 - qab * x / qap
    if abs(d) < FPMIN: d = FPMIN
    d = 1.0 / d
    h = d
    for m in range(1, MAXIT + 1):
        m2 = 2 * m
        aa = m * (b - m) * x / ((qam + m2) * (a + m2))
        d = 1.0 + aa * d
        if abs(d) < FPMIN: d = FPMIN
        c = 1.0 + aa / c
        if abs(c) < FPMIN: c = FPMIN
        d = 1.0 / d
        h *= d * c
        aa = -(a + m) * (qab + m) * x / ((a + m2) * (qap + m2))
        d = 1.0 + aa * d
        if abs(d) < FPMIN: d = FPMIN
        c = 1.0 + aa / c
        if abs(c) < FPMIN: c = FPMIN
        d = 1.0 / d
        de = d * c
        h *= de
        if abs(de - 1.0) < EPS: break
    return h

def _ribeta(a, b, x):
    if x <= 0.0: return 0.0
    if x >= 1.0: return 1.0
    lbeta = math.lgamma(a + b) - math.lgamma(a) - math.lgamma(b)
    front = math.exp(lbeta + a * math.log(x) + b * math.log(1.0 - x))
    if x < (a + 1.0) / (a + b + 2.0):
        return front * _betacf(a, b, x) / a
    return 1.0 - front * _betacf(b, a, 1.0 - x) / b

def _tcdf(t, df):
    x = df / (df + t * t)
    ib = _ribeta(df / 2.0, 0.5, x)
    return 1.0 - 0.5 * ib if t >= 0 else 0.5 * ib

def handler(df, confidence):
    if df is None or confidence is None or df <= 0:
        return None
    if not (0.0 < confidence < 1.0):
        return None
    p = 1.0 - (1.0 - confidence) / 2.0
    lo, hi = 0.0, 1000.0
    for _ in range(200):
        mid = 0.5 * (lo + hi)
        if _tcdf(mid, df) < p:
            lo = mid
        else:
            hi = mid
        if hi - lo < 1e-10:
            break
    return 0.5 * (lo + hi)
$$;

-- CI half-width on a mean: t*(n-1, conf) * stddev / sqrt(n).
CREATE OR REPLACE FUNCTION ANALYTICS.CI_HALFWIDTH(N DOUBLE, STDDEV DOUBLE, CONFIDENCE DOUBLE)
RETURNS DOUBLE
LANGUAGE SQL
COMMENT = 'Half-width of two-sided CI on a mean. NULL when n < 2.'
AS $$
    CASE
        WHEN N IS NULL OR STDDEV IS NULL OR N < 2 THEN NULL
        ELSE ANALYTICS.T_CRITICAL(N - 1, CONFIDENCE) * STDDEV / SQRT(N)
    END
$$;

GRANT USAGE ON FUNCTION ANALYTICS.T_CRITICAL(DOUBLE, DOUBLE)            TO ROLE VCH_ANALYST;
GRANT USAGE ON FUNCTION ANALYTICS.CI_HALFWIDTH(DOUBLE, DOUBLE, DOUBLE)  TO ROLE VCH_ANALYST;
