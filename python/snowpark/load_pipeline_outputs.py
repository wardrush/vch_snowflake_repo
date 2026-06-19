"""
load_pipeline_outputs.py — Snowpark stored procedure.

Ingests vch-labdata-processing output CSVs that have been PUT to
@RAW.PIPELINE_DROP into the RAW landing tables, writes one RAW.LOAD_BATCH
row per source file with the load-time PERIOD label, and dedupes by
source_file_sha256 so re-dropping the same file is a no-op (mirrors the
pipeline's own file-level dedupe).

Deploy: see sql/06_deploy_procs.sql (registers this as
RAW.LOAD_PIPELINE_OUTPUTS). For local testing, call main(session, ...)
with a Snowpark Session.

Dedupe strategy
---------------
Every pipeline row carries the pipeline-computed `source_file_sha256`
(hash of the raw source-file bytes — see upstream README). Rather than
recompute a digest, we COPY the file in, read the distinct
source_file_sha256 from the rows just loaded, and:
  * if that sha256 already exists in RAW.LOAD_BATCH -> delete the rows we
    just loaded (roll back this file) and record a DEDUPE skip;
  * otherwise -> keep them and write the LOAD_BATCH row.
This keeps RAW append-only in steady state while guaranteeing the same
source bytes never double-load.

Routing
-------
Filenames are pattern-matched (the exact enriched-export names are still
being pinned upstream — see docs/upstream_contract.md). Adjust ROUTES if
the upstream filenames change.
"""

from __future__ import annotations

import uuid
from typing import Optional

from snowflake.snowpark import Session

# filename substring -> (target table, optional forced report_type)
ROUTES = [
    ("import_manifest", "RAW.IMPORT_MANIFEST", None),
    ("disturbed_core", "RAW.ENRICHED_LAB_SAMPLES", "DISTURBED_CORE"),
    ("bulk_density", "RAW.ENRICHED_LAB_SAMPLES", "BULK_DENSITY"),
    ("enriched", "RAW.ENRICHED_LAB_SAMPLES", None),
    ("sampling", "RAW.SAMPLING_POINTS", None),
    ("field_id", "RAW.FIELD_ID_REVIEW", None),
]

FILE_FORMAT = "RAW.CSV_PIPELINE"


def _route_for(filename: str):
    name = filename.lower()
    for pattern, table, rtype in ROUTES:
        if pattern in name:
            return table, rtype
    return None, None


def _copy_into(session: Session, table: str, relative_path: str, load_id: str,
               report_type: Optional[str]) -> int:
    """COPY a staged CSV into a RAW table by header name; stamp load control."""
    session.sql(
        f"""
        COPY INTO {table}
        FROM @RAW.PIPELINE_DROP/{relative_path}
        FILE_FORMAT = (FORMAT_NAME = '{FILE_FORMAT}')
        MATCH_BY_COLUMN_NAME = CASE_INSENSITIVE
        ON_ERROR = 'ABORT_STATEMENT'
        """
    ).collect()

    # Rows from this load are the ones with NULL _load_id.
    session.sql(
        f"UPDATE {table} SET _load_id = '{load_id}' WHERE _load_id IS NULL"
    ).collect()

    if report_type and table == "RAW.ENRICHED_LAB_SAMPLES":
        session.sql(
            f"""UPDATE {table}
                   SET source_report_type = '{report_type}'
                 WHERE _load_id = '{load_id}'
                   AND (source_report_type IS NULL OR source_report_type = '')"""
        ).collect()

    return session.sql(
        f"SELECT COUNT(*) AS C FROM {table} WHERE _load_id = '{load_id}'"
    ).collect()[0]["C"]


def _loaded_sha256(session: Session, table: str, load_id: str) -> Optional[str]:
    r = session.sql(
        f"SELECT ANY_VALUE(source_file_sha256) AS S FROM {table} WHERE _load_id = '{load_id}'"
    ).collect()
    return r[0]["S"] if r else None


def _loaded_import_id(session: Session, table: str, load_id: str) -> Optional[str]:
    r = session.sql(
        f"SELECT ANY_VALUE(import_id) AS IID FROM {table} WHERE _load_id = '{load_id}'"
    ).collect()
    return r[0]["IID"] if r else None


def _sha256_already_loaded(session: Session, sha256: str) -> bool:
    if not sha256:
        return False
    cnt = session.sql(
        "SELECT COUNT(*) AS C FROM RAW.LOAD_BATCH WHERE source_file_sha256 = ?",
        params=[sha256],
    ).collect()[0]["C"]
    return cnt > 0


def main(session: Session, period_label: str, uploaded_by: str,
         period_year: Optional[str] = None, note: Optional[str] = None) -> str:
    """
    Stored-proc handler.

    period_label : 'BASELINE' or 'TREATED' — the agreed load-time period rule.
    uploaded_by  : analyst login recorded on the batch.
    Returns a human-readable per-file summary.
    """
    period_label = (period_label or "").strip().upper()
    if period_label not in ("BASELINE", "TREATED"):
        return "ERROR: period_label must be BASELINE or TREATED"

    files = session.sql("LIST @RAW.PIPELINE_DROP").collect()
    if not files:
        return "No files in @RAW.PIPELINE_DROP. PUT pipeline CSVs first."

    summary = []
    for f in files:
        # LIST 'name' looks like 'pipeline_drop/stg_bulk_density_samples.csv.gz'
        full = f["name"]
        relative_path = full.split("/", 1)[1] if "/" in full else full

        table, rtype = _route_for(relative_path)
        if table is None:
            summary.append(f"SKIP   {relative_path} (no route)")
            continue

        load_id = str(uuid.uuid4())
        try:
            rows = _copy_into(session, table, relative_path, load_id, rtype)
        except Exception as exc:  # noqa: BLE001 - report, keep going
            summary.append(f"ERROR  {relative_path}: {exc}")
            continue

        if rows == 0:
            summary.append(f"EMPTY  {relative_path} (0 rows loaded)")
            continue

        sha256 = _loaded_sha256(session, table, load_id)

        # If a prior batch already loaded these source bytes, roll back.
        if _sha256_already_loaded(session, sha256):
            session.sql(
                f"DELETE FROM {table} WHERE _load_id = '{load_id}'"
            ).collect()
            summary.append(f"DEDUPE {relative_path} (sha256 already loaded; rolled back {rows} rows)")
            continue

        import_id = _loaded_import_id(session, table, load_id)
        session.sql(
            """INSERT INTO RAW.LOAD_BATCH
               (load_id, source_file_name, source_file_sha256, import_id,
                period_label, period_year, target_table, rows_loaded, uploaded_by, note)
               SELECT ?, ?, ?, ?, ?, ?, ?, ?, ?, ?""",
            params=[load_id, relative_path, sha256, import_id, period_label,
                    period_year, table, rows, uploaded_by, note],
        ).collect()

        summary.append(f"LOAD   {relative_path} -> {table} ({rows} rows, {period_label})")

    return "\n".join(summary)
