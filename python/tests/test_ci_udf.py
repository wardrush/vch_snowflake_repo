"""
Tests for the Student's t / CI helpers in ci_udf.py.

Run:  pytest python/tests -q     (from repo root)
No Snowflake required — pure Python.
"""
import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "snowpark"))

from ci_udf import t_critical, ci_halfwidth, student_t_cdf  # noqa: E402

# Textbook two-sided t critical values (upper-tail .025 / .05).
TABLE_95 = {1: 12.706, 2: 4.303, 5: 2.571, 10: 2.228, 20: 2.086, 30: 2.042, 100: 1.984}
TABLE_90 = {1: 6.314, 5: 2.015, 10: 1.812, 30: 1.697}


def test_t_critical_95():
    for df, expected in TABLE_95.items():
        assert abs(t_critical(df, 0.95) - expected) < 0.01, df


def test_t_critical_90():
    for df, expected in TABLE_90.items():
        assert abs(t_critical(df, 0.90) - expected) < 0.01, df


def test_cdf_symmetry():
    # CDF(0) == 0.5 for any df; symmetric about 0.
    for df in (1, 4, 10, 50):
        assert abs(student_t_cdf(0.0, df) - 0.5) < 1e-9
        assert abs(student_t_cdf(2.0, df) + student_t_cdf(-2.0, df) - 1.0) < 1e-9


def test_ci_halfwidth_basic():
    # n=5, sd=1.0, 95% -> t*(4,.95)=2.776; hw = 2.776 * 1/sqrt(5)
    hw = ci_halfwidth(5, 1.0, 0.95)
    assert abs(hw - 2.776 / math.sqrt(5)) < 0.005


def test_ci_halfwidth_degenerate():
    assert math.isnan(ci_halfwidth(1, 1.0, 0.95))   # n<2
    assert math.isnan(ci_halfwidth(5, None, 0.95))  # no stddev
