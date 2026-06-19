"""
gen_spreadsheet02.py — Snowpark stored procedure.

Reads REPORTS.RPT_CARBON_BASELINE_GAINS, builds a formatted "Carbon
Baseline and Gains" workbook (Spreadsheet02) with openpyxl, and PUTs the
.xlsx to @REPORTS.GENERATED.

Parameterized by project / region / operation so a per-application run
emits just the rows for that BCarbon submission. Pass NULL/empty to
include everything.

Deploy: see sql/06_deploy_procs.sql (registers RAW... -> REPORTS.GEN_SPREADSHEET02
with PACKAGES=('snowflake-snowpark-python','openpyxl')).
"""

from __future__ import annotations

import io
from datetime import datetime
from typing import Optional

from snowflake.snowpark import Session
from snowflake.snowpark.functions import col, lower, lit

REPORT_VIEW = "REPORTS.RPT_CARBON_BASELINE_GAINS"
TARGET_STAGE = "@REPORTS.GENERATED"

TITLE = "Carbon Baseline and Gains"


def _build_workbook(rows, columns, subtitle: str) -> bytes:
    from openpyxl import Workbook
    from openpyxl.styles import Alignment, Font, PatternFill, Border, Side
    from openpyxl.utils import get_column_letter

    wb = Workbook()
    ws = wb.active
    ws.title = "Carbon Baseline & Gains"

    header_fill = PatternFill("solid", fgColor="1F4E2C")  # VCH green
    header_font = Font(bold=True, color="FFFFFF", size=11)
    title_font = Font(bold=True, size=16, color="1F4E2C")
    sub_font = Font(italic=True, size=10, color="555555")
    thin = Side(style="thin", color="CCCCCC")
    border = Border(left=thin, right=thin, top=thin, bottom=thin)

    # Title block
    ncols = max(len(columns), 1)
    ws.merge_cells(start_row=1, start_column=1, end_row=1, end_column=ncols)
    ws.cell(row=1, column=1, value=TITLE).font = title_font
    ws.merge_cells(start_row=2, start_column=1, end_row=2, end_column=ncols)
    ws.cell(row=2, column=1, value=subtitle).font = sub_font

    header_row = 4
    for c, name in enumerate(columns, start=1):
        cell = ws.cell(row=header_row, column=c, value=name)
        cell.fill = header_fill
        cell.font = header_font
        cell.alignment = Alignment(horizontal="center", vertical="center", wrap_text=True)
        cell.border = border

    for r, record in enumerate(rows, start=header_row + 1):
        for c, name in enumerate(columns, start=1):
            cell = ws.cell(row=r, column=c, value=record[name])
            cell.border = border
            if isinstance(record[name], (int, float)):
                cell.alignment = Alignment(horizontal="right")
                cell.number_format = "0.0000"

    # Column widths from header/content length
    for c, name in enumerate(columns, start=1):
        width = max(len(str(name)), 12) + 2
        ws.column_dimensions[get_column_letter(c)].width = min(width, 28)

    ws.freeze_panes = ws.cell(row=header_row + 1, column=1)

    buf = io.BytesIO()
    wb.save(buf)
    return buf.getvalue()


def main(session: Session,
         project: Optional[str] = None,
         region: Optional[str] = None,
         operation: Optional[str] = None) -> str:
    """
    Stored-proc handler. Returns the staged file path of the workbook.
    """
    df = session.table(REPORT_VIEW)

    # Filters are case-insensitive contains; the report view exposes
    # quoted column names, so reference them as-is.
    filt_desc = []
    if operation:
        df = df.filter(lower(col('"Operation"')) == operation.strip().lower())
        filt_desc.append(f"operation={operation}")
    # Project/region aren't columns on the report view by default; if you
    # add them to RPT_CARBON_BASELINE_GAINS, wire the filters here too.
    if project:
        filt_desc.append(f"project={project} (informational)")
    if region:
        filt_desc.append(f"region={region} (informational)")

    pdf = df.to_pandas()
    columns = list(pdf.columns)
    rows = pdf.to_dict(orient="records")

    if not rows:
        return "No rows matched the report filters; nothing generated."

    subtitle = "  ".join(filt_desc) if filt_desc else "All operations"
    subtitle = f"Generated {datetime.utcnow().strftime('%Y-%m-%d %H:%M UTC')}   |   {subtitle}"

    content = _build_workbook(rows, columns, subtitle)

    stamp = datetime.utcnow().strftime("%Y%m%dT%H%M%S")
    tag = (operation or "all").strip().lower().replace(" ", "_") or "all"
    filename = f"Spreadsheet02_Carbon_Baseline_and_Gains_{tag}_{stamp}.xlsx"

    # Write bytes to the stage via Snowpark file API.
    stream = io.BytesIO(content)
    session.file.put_stream(
        stream,
        f"{TARGET_STAGE}/{filename}",
        auto_compress=False,
        overwrite=True,
    )

    return f"{TARGET_STAGE}/{filename} ({len(rows)} rows)"
