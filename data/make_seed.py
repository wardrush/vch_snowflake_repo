"""
make_seed.py — generate tiny, anonymized seed CSVs in data/samples/.

These mimic the SHAPE of vch-labdata-processing output so the warehouse
can be exercised end-to-end without real lab data. Numbers are invented;
field/operation names are fictional. Hashes are internally consistent
(source_file_sha256 per file; record_hash per row) so the dedupe path and
lineage joins behave like the real pipeline.

Run:  python data/make_seed.py
"""
from __future__ import annotations

import csv
import hashlib
import json
import os
import random

random.seed(1639)  # nod to ST1639; deterministic output

OUT = os.path.join(os.path.dirname(__file__), "samples")
os.makedirs(OUT, exist_ok=True)


def file_sha(name: str) -> str:
    return hashlib.sha256(name.encode()).hexdigest()


def record_hash(d: dict) -> str:
    payload = json.dumps(d, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(payload.encode()).hexdigest()


# Two fictional operations, two fields each.
OPERATIONS = [
    ("Cedar Hollow Farms", "Cedar Hollow LLC", "J. Rivera",
     "Prairie Restoration", "ND-Central"),
    ("Big Sky Acres", "Big Sky Ag Co", "M. Thompson",
     "Prairie Restoration", "MT-East"),
]
FIELDS = {
    "Cedar Hollow Farms": [("12-145N-58W", 12, "145N", "58W", 46.9213, -98.1042),
                           ("13-145N-58W", 13, "145N", "58W", 46.9255, -98.0988)],
    "Big Sky Acres": [("07-021N-049E", 7, "021N", "49E", 47.5510, -104.2201),
                      ("08-021N-049E", 8, "021N", "49E", 47.5552, -104.2150)],
}

# Mean TOC% by (field, period): treated slightly higher to show a gain.
TOC_MEANS = {
    ("12-145N-58W", "BASELINE"): 2.10, ("12-145N-58W", "TREATED"): 2.55,
    ("13-145N-58W", "BASELINE"): 1.95, ("13-145N-58W", "TREATED"): 2.30,
    ("07-021N-049E", "BASELINE"): 2.40, ("07-021N-049E", "TREATED"): 2.72,
    ("08-021N-049E", "BASELINE"): 2.05, ("08-021N-049E", "TREATED"): 2.41,
}

N_REPS = 5  # samples per field per period


def dc_rows_for(period: str, sha: str, import_id: str):
    rows = []
    rn = 0
    for op, company, farmer, project, region in OPERATIONS:
        for (fid, sec, twp, rng, lat, lon) in FIELDS[op]:
            mean = TOC_MEANS[(fid, period)]
            for _ in range(N_REPS):
                rn += 1
                toc = round(random.gauss(mean, 0.18), 3)
                om = round(toc * 1.72 + random.gauss(0, 0.1), 3)  # van Bemmelen-ish
                base = {
                    "import_id": import_id,
                    "source_row_number": rn,
                    "source_file_sha256": sha,
                    "source_lab_name": "AGVISE",
                    "source_report_type": "DISTURBED_CORE",
                    "date_received": "2026-03-23",
                    "date_reported": "2026-04-02",
                    "account_number": "VCH-001",
                    "lab_reference_number": f"ST1639-{rn:03d}",
                    "lab_number": f"L{rn:05d}",
                    "sample_field_id": fid,
                    "sample_id": f"{fid}-{rn:02d}",
                    "sample_type": "regular",
                    "depth_range": "0-12",
                    "canonical_farmer": farmer,
                    "canonical_operation": op,
                    "canonical_company": company,
                    "canonical_project": project,
                    "canonical_region": region,
                    "canonical_field_id": fid,
                    "plss_section": sec, "plss_township": twp, "plss_range": rng,
                    "latitude_decimal": lat, "longitude_decimal": lon,
                    "soil_type": "Silt loam", "stratification": "A",
                    "match_status": "matched", "match_score": 1.0,
                    "review_status": "auto",
                    "organic_matter_pct": om,
                    "total_carbon_pct": round(toc + random.uniform(0.0, 0.4), 3),
                    "cce_pct": round(random.uniform(0.0, 1.5), 3),
                    "toc_pct": toc,
                }
                base["record_hash"] = record_hash(base)
                rows.append(base)
    return rows


def bd_rows(sha: str, import_id: str):
    rows = []
    rn = 0
    for op, company, farmer, project, region in OPERATIONS:
        for (fid, sec, twp, rng, lat, lon) in FIELDS[op]:
            for _ in range(3):
                rn += 1
                bd = round(random.gauss(1.32, 0.06), 3)
                base = {
                    "import_id": import_id,
                    "source_row_number": rn,
                    "source_file_sha256": sha,
                    "source_lab_name": "AGVISE",
                    "source_report_type": "BULK_DENSITY",
                    "date_received": "2026-03-23",
                    "date_reported": "2026-04-02",
                    "account_number": "VCH-001",
                    "lab_reference_number": f"ST1639BD-{rn:03d}",
                    "lab_number": f"B{rn:05d}",
                    "sample_field_id": fid,
                    "sample_id": f"{fid}-BD-{rn:02d}",
                    "sample_type": "core",
                    "depth_range": "0-12",
                    "canonical_farmer": farmer, "canonical_operation": op,
                    "canonical_company": company, "canonical_project": project,
                    "canonical_region": region, "canonical_field_id": fid,
                    "plss_section": sec, "plss_township": twp, "plss_range": rng,
                    "latitude_decimal": lat, "longitude_decimal": lon,
                    "soil_type": "Silt loam", "stratification": "A",
                    "match_status": "matched", "match_score": 1.0,
                    "review_status": "auto",
                    "core_length_in": 12, "core_diameter_in": 1.5,
                    "core_volume_cm3": round(347.5, 1),
                    "field_moist_weight_g": round(540 + random.uniform(-20, 20), 1),
                    "oven_dry_weight_g": round(459 + random.uniform(-20, 20), 1),
                    "gravel_weight_g": round(random.uniform(0, 8), 1),
                    "gravel_volume_cm3": round(random.uniform(0, 3), 1),
                    "fine_soil_weight_g": round(455 + random.uniform(-20, 20), 1),
                    "bulk_density_raw": round(bd + 0.02, 3),
                    "bulk_density_cf": bd,
                    "coarse_fragment_pct": round(random.uniform(0, 4), 2),
                    "inorganic_carbon_pct": round(random.uniform(0, 0.3), 3),
                    "om_loi_pct": round(random.uniform(3, 6), 3),
                    "moisture_pct": round(random.uniform(14, 20), 2),
                }
                base["record_hash"] = record_hash(base)
                rows.append(base)
    return rows


def sampling_rows(sha: str, import_id: str):
    rows = []
    rn = 0
    for op, company, farmer, project, region in OPERATIONS:
        for (fid, sec, twp, rng, lat, lon) in FIELDS[op]:
            rn += 1
            base = {
                "import_id": import_id, "source_row_number": rn,
                "source_file_sha256": sha,
                "customer": op, "project": project, "region": region,
                "contract_start": "2025-04-01", "total_acres": 320,
                "field_id": fid,
                "plss_section": sec, "plss_township": twp, "plss_range": rng,
                "latitude_dms": "", "longitude_dms": "",
                "latitude_decimal": lat, "longitude_decimal": lon,
                "soil_type": "Silt loam", "stratification": "A",
                "sample_density": 1.0, "pct_of_field": 50.0,
            }
            base["record_hash"] = record_hash(base)
            rows.append(base)
    return rows


def write_csv(path, rows):
    if not rows:
        return
    cols = list(rows[0].keys())
    with open(path, "w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=cols)
        w.writeheader()
        w.writerows(rows)
    print(f"wrote {path} ({len(rows)} rows)")


def main():
    base_sha = file_sha("disturbed_core_baseline")
    trt_sha = file_sha("disturbed_core_treated")
    bd_sha = file_sha("bulk_density")
    samp_sha = file_sha("sampling")

    dc_base = dc_rows_for("BASELINE", base_sha, "imp_dc_base")
    dc_trt = dc_rows_for("TREATED", trt_sha, "imp_dc_trt")
    bd = bd_rows(bd_sha, "imp_bd")
    samp = sampling_rows(samp_sha, "imp_samp")

    write_csv(os.path.join(OUT, "stg_disturbed_core_samples__baseline.csv"), dc_base)
    write_csv(os.path.join(OUT, "stg_disturbed_core_samples__treated.csv"), dc_trt)
    write_csv(os.path.join(OUT, "stg_bulk_density_samples.csv"), bd)
    write_csv(os.path.join(OUT, "parsed_sampling_data.csv"), samp)

    # import_manifest: one row per source file
    manifest = [
        {"import_id": "imp_dc_base", "source_file_name": "stg_disturbed_core_samples__baseline.csv",
         "source_file_sha256": base_sha, "parser_name": "agvise_disturbed_core",
         "parser_version": "0.1.0", "source_report_type": "DISTURBED_CORE", "status": "ok",
         "rows_parsed": len(dc_base), "rows_written": len(dc_base),
         "date_received": "2026-03-23", "date_reported": "2026-04-02",
         "account_number": "VCH-001", "uploaded_by": "seed",
         "processed_at": "2026-04-02T10:00:00", "warnings_json": "[]", "errors_json": "[]"},
        {"import_id": "imp_dc_trt", "source_file_name": "stg_disturbed_core_samples__treated.csv",
         "source_file_sha256": trt_sha, "parser_name": "agvise_disturbed_core",
         "parser_version": "0.1.0", "source_report_type": "DISTURBED_CORE", "status": "ok",
         "rows_parsed": len(dc_trt), "rows_written": len(dc_trt),
         "date_received": "2026-03-23", "date_reported": "2026-04-02",
         "account_number": "VCH-001", "uploaded_by": "seed",
         "processed_at": "2026-04-02T10:00:00", "warnings_json": "[]", "errors_json": "[]"},
        {"import_id": "imp_bd", "source_file_name": "stg_bulk_density_samples.csv",
         "source_file_sha256": bd_sha, "parser_name": "agvise_bulk_density",
         "parser_version": "0.1.0", "source_report_type": "BULK_DENSITY", "status": "ok",
         "rows_parsed": len(bd), "rows_written": len(bd),
         "date_received": "2026-03-23", "date_reported": "2026-04-02",
         "account_number": "VCH-001", "uploaded_by": "seed",
         "processed_at": "2026-04-02T10:00:00", "warnings_json": "[]", "errors_json": "[]"},
    ]
    write_csv(os.path.join(OUT, "import_manifest.csv"), manifest)

    # field_id review: one fictional unresolved id
    review = [{
        "import_id": "imp_dc_base", "source_row_number": 99,
        "source_file_sha256": base_sha, "raw_field_id": "S12 T145 R58 (??)",
        "normalized_guess": "12-145N-58W", "match_score": 0.72,
        "candidates_json": json.dumps(["12-145N-58W", "13-145N-58W"]),
        "review_status": "pending", "reviewer_note": "",
    }]
    write_csv(os.path.join(OUT, "field_id_normalization_review.csv"), review)


if __name__ == "__main__":
    main()
