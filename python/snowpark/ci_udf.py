"""
ci_udf.py — Student's t critical values + confidence-interval helpers.

Pure-Python (no scipy/numpy) so it runs as a Snowflake Python UDF with no
external packages. The handlers here are the canonical, unit-testable
source; the same logic is registered as SQL UDFs in
sql/04_analytics/00_ci_udf.sql (keep the two in sync).

Statistics
----------
We need a two-sided Student's t critical value t*(df, conf) to build a
confidence interval on a sample mean:

    CI = mean ± t*(df, conf) * (stddev / sqrt(n)),  df = n - 1

There is no inverse-t in Snowflake SQL, so we:
  1. compute the Student's t CDF from the regularized incomplete beta
     function (Lentz continued fraction), then
  2. invert it by bisection to get the critical value.

References: methodology.md (Spertus; NinthWonder STA). The MVP reproduces
the treated-mean t-CI to match the existing ST1639_TOC_pivot.csv.
"""

from __future__ import annotations

import math

# ---------------------------------------------------------------------------
# Regularized incomplete beta function  I_x(a, b)
# ---------------------------------------------------------------------------


def _betacf(a: float, b: float, x: float) -> float:
    """Continued fraction for the incomplete beta (Numerical Recipes betacf)."""
    MAXIT = 200
    EPS = 3.0e-12
    FPMIN = 1.0e-300

    qab = a + b
    qap = a + 1.0
    qam = a - 1.0
    c = 1.0
    d = 1.0 - qab * x / qap
    if abs(d) < FPMIN:
        d = FPMIN
    d = 1.0 / d
    h = d
    for m in range(1, MAXIT + 1):
        m2 = 2 * m
        aa = m * (b - m) * x / ((qam + m2) * (a + m2))
        d = 1.0 + aa * d
        if abs(d) < FPMIN:
            d = FPMIN
        c = 1.0 + aa / c
        if abs(c) < FPMIN:
            c = FPMIN
        d = 1.0 / d
        h *= d * c
        aa = -(a + m) * (qab + m) * x / ((a + m2) * (qap + m2))
        d = 1.0 + aa * d
        if abs(d) < FPMIN:
            d = FPMIN
        c = 1.0 + aa / c
        if abs(c) < FPMIN:
            c = FPMIN
        d = 1.0 / d
        de = d * c
        h *= de
        if abs(de - 1.0) < EPS:
            break
    return h


def reg_incomplete_beta(a: float, b: float, x: float) -> float:
    """Regularized incomplete beta I_x(a, b), 0 <= x <= 1."""
    if x <= 0.0:
        return 0.0
    if x >= 1.0:
        return 1.0
    lbeta = math.lgamma(a + b) - math.lgamma(a) - math.lgamma(b)
    front = math.exp(lbeta + a * math.log(x) + b * math.log(1.0 - x))
    if x < (a + 1.0) / (a + b + 2.0):
        return front * _betacf(a, b, x) / a
    return 1.0 - front * _betacf(b, a, 1.0 - x) / b


# ---------------------------------------------------------------------------
# Student's t CDF and inverse (critical value)
# ---------------------------------------------------------------------------


def student_t_cdf(t: float, df: float) -> float:
    """CDF of Student's t with df degrees of freedom."""
    if df <= 0:
        return float("nan")
    x = df / (df + t * t)
    ib = reg_incomplete_beta(df / 2.0, 0.5, x)
    if t >= 0:
        return 1.0 - 0.5 * ib
    return 0.5 * ib


def t_critical(df: float, confidence: float = 0.95) -> float:
    """
    Two-sided Student's t critical value t*(df, confidence).

    confidence is the CI level (e.g. 0.95 -> alpha 0.05 -> upper-tail 0.975).
    Returns NaN for df <= 0 (e.g. n < 2, no spread to estimate).
    """
    if df is None or df <= 0:
        return float("nan")
    if not (0.0 < confidence < 1.0):
        raise ValueError("confidence must be in (0, 1)")
    p = 1.0 - (1.0 - confidence) / 2.0  # upper-tail probability, e.g. 0.975

    # Bisection on the CDF: monotonic in t, so this is robust.
    lo, hi = 0.0, 1000.0
    for _ in range(200):
        mid = 0.5 * (lo + hi)
        if student_t_cdf(mid, df) < p:
            lo = mid
        else:
            hi = mid
        if hi - lo < 1e-10:
            break
    return 0.5 * (lo + hi)


def ci_halfwidth(n: int, stddev: float, confidence: float = 0.95) -> float:
    """
    Half-width of the two-sided CI on a mean:
        t*(n-1, confidence) * stddev / sqrt(n)
    Returns NaN if n < 2 or stddev is NULL.
    """
    if n is None or stddev is None or n < 2:
        return float("nan")
    return t_critical(n - 1, confidence) * stddev / math.sqrt(n)


# ---------------------------------------------------------------------------
# Snowflake UDF entry points (named to match the SQL registration)
# ---------------------------------------------------------------------------


def t_critical_udf(df, confidence):  # pragma: no cover - thin wrapper
    if df is None or confidence is None:
        return None
    val = t_critical(float(df), float(confidence))
    return None if math.isnan(val) else val


def ci_halfwidth_udf(n, stddev, confidence):  # pragma: no cover - thin wrapper
    if n is None or stddev is None or confidence is None:
        return None
    val = ci_halfwidth(int(n), float(stddev), float(confidence))
    return None if math.isnan(val) else val


if __name__ == "__main__":
    # Quick sanity check against well-known textbook values.
    checks = [
        (1, 0.95, 12.706),
        (5, 0.95, 2.571),
        (10, 0.95, 2.228),
        (30, 0.95, 2.042),
        (10, 0.90, 1.812),
    ]
    for df, conf, expected in checks:
        got = t_critical(df, conf)
        print(f"t*({df}, {conf}) = {got:.4f}  (expected ~{expected})")
