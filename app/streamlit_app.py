"""Review LEAD High Needs identification on the mart this package builds."""

from __future__ import annotations

from pathlib import Path

import pandas as pd
import streamlit as st

from charts import category_bar, checks_bar, criterion_bar
from data import (
    CHECK_BASIS,
    CRITERIA,
    filter_codes,
    filter_population,
    is_demo_database,
    load_beneficiaries,
    load_checks,
    load_code_list,
    package_version,
    population_summary,
    resolve_database,
    criterion_counts,
    checks_by_date,
)

STATUS = {
    "All": "all",
    "High needs": "high_needs",
    "Not high needs": "not_high_needs",
}

EVIDENCE_COLUMNS = {
    "check_date": "Check",
    "check_basis": "Basis",
    "criteria_any_met": "Met",
    "criteria_met": "Criteria met",
    "lookback_start_12": "12-month start",
    "lookback_start_60": "60-month start",
    "lookback_end": "Lookback end",
    "mobility_inpatient_claim_count": "Inpatient mobility claims",
    "mobility_other_service_date_count": "Other mobility dates",
    "frailty_dme_service_date_count": "Frailty equipment dates",
    "unplanned_admission_count": "Unplanned admissions",
    "snf_days": "SNF days",
    "has_esrd": "ESRD",
    "ad_risk_score": "A&D score",
    "esrd_risk_score": "ESRD score",
    "kim_frailty_score": "Kim score",
    "risk_score_status": "Score status",
}


@st.cache_data(show_spinner=False)
def cached_mart(database: str, mtime_ns: int) -> tuple[pd.DataFrame, pd.DataFrame]:
    del mtime_ns
    path = Path(database)
    return load_beneficiaries(path), load_checks(path)


@st.cache_data(show_spinner=False)
def cached_codes(database: str, mtime_ns: int, kind: str) -> pd.DataFrame:
    del mtime_ns
    return load_code_list(kind, Path(database))


def _display_checks(frame: pd.DataFrame) -> pd.DataFrame:
    columns = [column for column in EVIDENCE_COLUMNS if column in frame.columns]
    columns.extend(
        check_key for _, check_key, _ in CRITERIA if check_key in frame.columns
    )
    shown = frame[columns].rename(columns=EVIDENCE_COLUMNS)
    rename_flags = {check_key: label for _, check_key, label in CRITERIA}
    shown = shown.rename(columns=rename_flags)
    if "Basis" in shown.columns:
        shown["Basis"] = shown["Basis"].map(lambda value: CHECK_BASIS.get(value, value))
    return shown


def _person_table(people: pd.DataFrame) -> pd.DataFrame:
    flags = {key: label for key, _, label in CRITERIA}
    columns = [
        "person_id",
        "member_id",
        "data_source",
        "high_needs",
        "first_high_needs_check_date",
        "criteria_met_at_first_check",
        "checks_evaluated",
        *flags,
    ]
    present = [column for column in columns if column in people.columns]
    shown = people[present].rename(
        columns={
            "person_id": "Person",
            "member_id": "Member",
            "data_source": "Data source",
            "high_needs": "High needs",
            "first_high_needs_check_date": "First qualifying check",
            "criteria_met_at_first_check": "Criteria at first check",
            "checks_evaluated": "Checks",
            **flags,
        }
    )
    return shown.sort_values(
        ["High needs", "Person"], ascending=[False, True]
    ).reset_index(drop=True)


def _overview(people: pd.DataFrame, observed: pd.DataFrame, summary: dict) -> None:
    year = ", ".join(str(value) for value in summary["performance_years"]) or "—"
    st.caption(
        f"Performance year {year}. "
        "High needs stays on for the year once any observed check meets a criterion."
    )
    metric_cols = st.columns(4)
    metric_cols[0].metric("Aligned", summary["aligned"])
    metric_cols[1].metric("High needs", summary["high_needs"])
    metric_cols[2].metric("Share", f"{summary['rate']:.0%}")
    metric_cols[3].metric("Check rows", summary["checks"])
    left, right = st.columns(2)
    with left:
        st.plotly_chart(
            criterion_bar(criterion_counts(people, on_check=False), "Sticky criteria"),
            width="stretch",
        )
    with right:
        st.plotly_chart(
            checks_bar(checks_by_date(observed)),
            width="stretch",
        )


def _criteria(observed: pd.DataFrame, summary: dict) -> None:
    if not summary["check_dates"]:
        st.info("No checks in this filter.")
        return
    selected = st.selectbox(
        "Check",
        options=summary["check_dates"],
        format_func=str,
    )
    at_check = observed[observed["check_date"] == selected]
    if at_check.empty:
        st.info("No beneficiaries on this check.")
        return
    sample = at_check.iloc[0]
    basis = CHECK_BASIS.get(sample["check_basis"], sample["check_basis"])
    st.caption(
        f"{basis}. 12-month lookback {sample['lookback_start_12']} to "
        f"{sample['lookback_end']}. Frailty equipment lookback "
        f"{sample['lookback_start_60']} to {sample['lookback_end']}."
    )
    met = int(at_check["criteria_any_met"].sum())
    st.metric("Met a criterion at this check", f"{met} of {len(at_check)}")
    st.plotly_chart(
        criterion_bar(criterion_counts(at_check, on_check=True), "Criteria at this check"),
        width="stretch",
    )
    qualified = at_check[at_check["criteria_any_met"]].sort_values("person_id")
    st.dataframe(_display_checks(qualified), width="stretch", hide_index=True)


def _beneficiaries(people: pd.DataFrame, observed: pd.DataFrame) -> None:
    if people.empty:
        st.info("No beneficiaries in this filter.")
        return
    st.dataframe(_person_table(people), width="stretch", hide_index=True)
    ordered = people.sort_values(
        ["high_needs", "person_id"], ascending=[False, True]
    ).reset_index(drop=True)
    labels = [
        f"{row.person_id} · {row.data_source}"
        for row in ordered.itertuples(index=False)
    ]
    choice = st.selectbox("Beneficiary", options=labels, index=0)
    selected = ordered.iloc[labels.index(choice)]
    trail = observed[
        (observed["person_id"] == selected["person_id"])
        & (observed["data_source"] == selected["data_source"])
    ].sort_values("check_date")
    st.dataframe(_display_checks(trail), width="stretch", hide_index=True)


def _code_list_label(kind: str) -> str:
    if kind == "mobility":
        return "Appendix B Table B.1 mobility diagnoses"
    return "Appendix B Table B.2 frailty equipment"


def _code_lists(database: str, mtime_ns: int) -> None:
    kind = st.radio(
        "List",
        options=["mobility", "frailty"],
        format_func=_code_list_label,
        horizontal=True,
    )
    try:
        codes = cached_codes(database, mtime_ns, kind)
    except LookupError as exc:
        st.info(str(exc))
        return
    query = st.text_input("Code or category", placeholder="G35 or hospital bed")
    matched = filter_codes(codes, query)
    st.caption(f"{len(matched)} of {len(codes)} codes")
    st.plotly_chart(
        category_bar(matched, "Codes by category"),
        width="stretch",
    )
    st.dataframe(matched, width="stretch", hide_index=True)


def main() -> None:
    st.set_page_config(page_title="High Needs", layout="wide")
    st.title("High Needs")
    st.caption(f"high_needs {package_version()} identification review")
    try:
        database = resolve_database()
        mtime_ns = database.stat().st_mtime_ns
        beneficiaries, checks = cached_mart(str(database), mtime_ns)
    except (FileNotFoundError, LookupError) as exc:
        st.error(str(exc))
        st.stop()

    demo = (
        "Demonstration mart built from the package fixture."
        if is_demo_database(database)
        else "Mart opened from the mounted database."
    )
    st.sidebar.header("Population")
    st.sidebar.caption(demo)
    st.sidebar.caption(str(database))
    sources = sorted(beneficiaries["data_source"].dropna().unique())
    selected_sources = st.sidebar.multiselect(
        "Data source",
        options=sources,
        default=sources,
    )
    status_label = st.sidebar.radio("Status", options=list(STATUS), index=0)
    people, observed = filter_population(
        beneficiaries,
        checks,
        selected_sources,
        STATUS[status_label],
    )
    summary = population_summary(people, observed)

    overview, criteria, beneficiaries_tab, codes = st.tabs(
        ["Overview", "Checks", "Beneficiaries", "Code lists"]
    )
    with overview:
        _overview(people, observed, summary)
    with criteria:
        _criteria(observed, summary)
    with beneficiaries_tab:
        _beneficiaries(people, observed)
    with codes:
        _code_lists(str(database), mtime_ns)


if __name__ == "__main__":  # pragma: no cover
    main()
