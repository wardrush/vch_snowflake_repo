# Methodology — Carbon Gain & Confidence Intervals

## Headline statistic

For each `operation × location × period` we compute, over disturbed-core (DC)
assays, the **mean total organic carbon** `mean(TOC%)`, its sample standard
deviation, and `n`. Carbon gain for a field is:

```
carbon_gain = mean(TOC% | treated) − mean(TOC% | baseline)
```

`period ∈ {BASELINE, TREATED}` is the explicit load-time label from
`RAW.LOAD_BATCH` (see `upstream_contract.md`), not anything the raw pipeline
emits.

## Confidence intervals

Snowflake SQL has no inverse-t, so the Student's **t critical value**
`t*(df, conf)` is computed in a Python UDF (`ANALYTICS.T_CRITICAL`) from the
regularized incomplete beta function, inverted by bisection. The canonical,
unit-tested source is `python/snowpark/ci_udf.py`; the inline SQL registration
in `sql/04_analytics/00_ci_udf.sql` mirrors it. Verified against textbook
values (e.g. `t*(10, 0.95) = 2.228`, `t*(5, 0.95) = 2.571`).

### MVP basis: treated-mean t-CI

`ANALYTICS.CARBON_GAIN_CI` reports a two-sided t-CI on the **treated mean** at
90% and 95%:

```
half_width = t*(n_treated − 1, conf) × stddev_treated / sqrt(n_treated)
CI         = mean_treated ± half_width
```

This **reproduces the shape of the existing `ST1639_TOC_pivot.csv`**, whose CIs
were verified to be t-CIs on the treated mean. Use this for regression-checking
against the legacy spreadsheet.

### More defensible basis: two-sample gain CI (Welch)

For crediting, a CI on the **gain itself** is more defensible. The view also
computes a Welch two-sample 95% CI half-width:

```
SE_gain   = sqrt( sd_t²/n_t + sd_b²/n_b )
df        = (sd_t²/n_t + sd_b²/n_b)²
          / ( (sd_t²/n_t)²/(n_t−1) + (sd_b²/n_b)²/(n_b−1) )      # Welch–Satterthwaite
half_width = t*(df, 0.95) × SE_gain
```

**Decision to record at hand-off:** which of these is the *headline* crediting
number. MVP keeps the treated-mean CI as the headline to match the legacy
pivot; the Welch gain CI is provided alongside (`gain_ci95_halfwidth`) and is
the recommended figure for BCarbon submissions once reviewed.

## Phase 2 — mass-basis carbon stock

`ANALYTICS.CARBON_STOCK_MASSBASIS` converts TOC% to **tons C per acre** using
bulk density (the basis BCarbon credits on):

```
tC/acre = (TOC% / 100) × bulk_density_cf (g/cm³) × depth (cm) × 40.4686
```

The constant 40.4686 = 0.01 m/cm × 4046.86 m²/acre (t/m³ ≡ g/cm³). Depth is
parsed from `depth_range` (inches → cm). Where a field has no BD assay, a
configurable default BD of **1.30 g/cm³** is used and flagged
(`used_default_bd`). Refine the default and depth handling before crediting.

## References

- Spertus, *confidence intervals for soil carbon stock change* (CI definition).
- NinthWonder Soil Test Analytics (STA) — TOC summary + pivot conventions.
- Legacy regression reference: `ST1639_TOC_pivot.csv`,
  `Spreadsheet02_Carbon Baseline and Gains_V02.xlsx`.

## Seed regression reference

`data/make_seed.py` (deterministic, `seed=1639`) produces these expected
per-field figures, useful as a smoke test that the SQL reproduces the math:

| field          | n_b | mean_b | n_t | mean_t | gain  | treated 95% ± |
|----------------|-----|--------|-----|--------|-------|---------------|
| 07-021N-049E   | 5   | 2.432  | 5   | 2.686  | 0.254 | 0.196 |
| 08-021N-049E   | 5   | 1.954  | 5   | 2.378  | 0.423 | 0.114 |
| 12-145N-58W    | 5   | 2.187  | 5   | 2.642  | 0.455 | 0.241 |
| 13-145N-58W    | 5   | 1.882  | 5   | 2.275  | 0.392 | 0.119 |

(Numbers are from invented seed data, not real lab results.)
