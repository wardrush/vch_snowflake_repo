"""
vch_app.py — Streamlit-in-Snowflake app for VCH analysts.

Self-serve flow, no local Snowflake setup required:
  1. Upload the vch-labdata-processing output CSVs.
  2. Set the PERIOD label (baseline / treated) for this drop.
  3. Call RAW.LOAD_PIPELINE_OUTPUTS to ingest + record the batch.
  4. Preview dim/fact counts and the carbon-gain table.
  5. Generate and download the Carbon Baseline and Gains workbook.

Runs inside Snowflake (SiS): the active session is obtained from
snowflake.snowpark.context.get_active_session(). Deploy with
sql/07_deploy_streamlit.sql.
"""

from __future__ import annotations

import streamlit as st
from snowflake.snowpark.context import get_active_session

st.set_page_config(page_title="VCH Carbon Warehouse", page_icon="🌱", layout="wide")
session = get_active_session()

st.title("🌱 VCH Carbon Warehouse")
st.caption(
    "Load enriched lab data from vch-labdata-processing, label the period, "
    "and generate the Carbon Baseline and Gains report."
)

STAGE = "@RAW.PIPELINE_DROP"

# ---------------------------------------------------------------------
# 1) Upload + 2) Period label + 3) Load
# ---------------------------------------------------------------------
st.header("1 · Upload pipeline output & load")

col_a, col_b = st.columns([2, 1])
with col_a:
    uploaded = st.file_uploader(
        "Pipeline CSVs (import_manifest, disturbed_core, bulk_density, sampling, field_id_review)",
        type=["csv"],
        accept_multiple_files=True,
    )
with col_b:
    period = st.radio("Period label for this drop", ["BASELINE", "TREATED"], index=0)
    uploaded_by = st.text_input("Uploaded by", value=st.experimental_user.get("user_name", ""))
    period_year = st.text_input("Period year (optional)", value="")

if st.button("Stage & load", type="primary", disabled=not uploaded):
    with st.status("Staging files and loading…", expanded=True) as status:
        for f in uploaded:
            # Write the uploaded bytes to the internal stage.
            session.file.put_stream(
                f, f"{STAGE}/{f.name}", auto_compress=False, overwrite=True
            )
            st.write(f"staged `{f.name}`")
        st.write("Calling RAW.LOAD_PIPELINE_OUTPUTS…")
        result = session.call(
            "RAW.LOAD_PIPELINE_OUTPUTS",
            period, uploaded_by or "streamlit_user", period_year or None, None,
        )
        st.code(result, language="text")
        status.update(label="Load complete", state="complete")

# ---------------------------------------------------------------------
# 4) Preview model counts + carbon gain
# ---------------------------------------------------------------------
st.header("2 · Preview")

if st.button("Refresh model counts"):
    st.session_state["refresh"] = True

if st.session_state.get("refresh"):
    c1, c2, c3, c4 = st.columns(4)
    counts = {
        "Lab samples (fct)": "SELECT COUNT(*) C FROM MARTS.FCT_LAB_SAMPLE",
        "Sampling points (fct)": "SELECT COUNT(*) C FROM MARTS.FCT_SAMPLING_POINT",
        "Operations (dim)": "SELECT COUNT(*) C FROM MARTS.DIM_OPERATION",
        "Locations (dim)": "SELECT COUNT(*) C FROM MARTS.DIM_LOCATION",
    }
    for (label, sql), col_box in zip(counts.items(), (c1, c2, c3, c4)):
        val = session.sql(sql).collect()[0]["C"]
        col_box.metric(label, f"{val:,}")

    st.subheader("Carbon gain & confidence intervals")
    gain = session.table("ANALYTICS.CARBON_GAIN_CI").to_pandas()
    st.dataframe(gain, use_container_width=True)

# ---------------------------------------------------------------------
# 5) Generate report
# ---------------------------------------------------------------------
st.header("3 · Generate Carbon Baseline & Gains workbook")

op_filter = st.text_input("Operation filter (blank = all)", value="")
if st.button("Generate Spreadsheet02"):
    with st.spinner("Building workbook…"):
        path = session.call(
            "REPORTS.GEN_SPREADSHEET02", None, None, op_filter or None
        )
    st.success(f"Generated: {path}")
    st.caption(
        "Download from the @REPORTS.GENERATED stage "
        "(Streamlit-in-Snowflake cannot stream stage files directly; use "
        "`GET @REPORTS.GENERATED/...` or Snowsight → Data → Stages)."
    )
    files = session.sql("LIST @REPORTS.GENERATED").to_pandas()
    st.dataframe(files[["name", "size", "last_modified"]], use_container_width=True)
