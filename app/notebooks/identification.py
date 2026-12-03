import marimo

__generated_with = "0.26.0"
app = marimo.App(width="medium", app_title="High Needs identification")


@app.cell
def _():
    import sys
    from pathlib import Path

    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

    import marimo as mo
    import pandas as pd

    from charts import checks_bar, criterion_bar
    from data import (
        CHECK_BASIS,
        CRITERIA,
        checks_by_date,
        criterion_counts,
        filter_population,
        is_demo_database,
        load_beneficiaries,
        load_checks,
        package_version,
        population_summary,
        resolve_database,
    )

    return (  # pragma: no cover
        CHECK_BASIS,
        CRITERIA,
        checks_bar,
        checks_by_date,
        criterion_bar,
        criterion_counts,
        filter_population,
        is_demo_database,
        load_beneficiaries,
        load_checks,
        mo,
        package_version,
        pd,
        population_summary,
        resolve_database,
    )


@app.cell
def _(is_demo_database, load_beneficiaries, load_checks, mo, package_version, resolve_database):
    database = resolve_database()
    beneficiaries = load_beneficiaries(database)
    checks = load_checks(database)
    source_note = (
        "Demonstration mart built from the package fixture."
        if is_demo_database(database)
        else "Mart opened from the mounted database."
    )
    mo.md(
        f"""
        # High Needs identification

        Package `high_needs` {package_version()}. This notebook reads
        `beneficiary` and `criteria_by_check` from `{database}`.

        {source_note}
        """
    )
    return beneficiaries, checks  # pragma: no cover


@app.cell
def _(beneficiaries, mo):
    sources = sorted(beneficiaries["data_source"].dropna().unique())
    source_picker = mo.ui.multiselect(
        options=sources,
        value=sources,
        label="Data source",
    )
    status_picker = mo.ui.radio(
        options=["All", "High needs", "Not high needs"],
        value="All",
        label="Status",
        inline=True,
    )
    mo.hstack([source_picker, status_picker], justify="start", gap=2)
    return source_picker, status_picker  # pragma: no cover


@app.cell
def _(
    beneficiaries,
    checks,
    checks_bar,
    checks_by_date,
    criterion_bar,
    criterion_counts,
    filter_population,
    mo,
    population_summary,
    source_picker,
    status_picker,
):
    status = {
        "All": "all",
        "High needs": "high_needs",
        "Not high needs": "not_high_needs",
    }[status_picker.value]
    people, observed = filter_population(
        beneficiaries,
        checks,
        list(source_picker.value),
        status,
    )
    summary = population_summary(people, observed)
    year = ", ".join(str(value) for value in summary["performance_years"]) or "—"
    mo.vstack(
        [
            mo.md(
                f"""
                **Performance year {year}.** High needs stays on for the year
                once any observed check meets a criterion.

                | Aligned | High needs | Share | Check rows |
                | --- | --- | --- | --- |
                | {summary["aligned"]} | {summary["high_needs"]} | {summary["rate"]:.0%} | {summary["checks"]} |
                """
            ),
            criterion_bar(criterion_counts(people, on_check=False), "Sticky criteria"),
            checks_bar(checks_by_date(observed)),
        ]
    )
    return observed, people, summary  # pragma: no cover


@app.cell
def _(mo, observed, people):
    person_ids = sorted(people["person_id"].astype(str).unique()) if len(people) else []
    if person_ids:
        person = mo.ui.dropdown(options=person_ids, value=person_ids[0], label="Beneficiary")
    else:
        person = None
        mo.md("No beneficiaries in this filter.")
    person
    return (person,)  # pragma: no cover


@app.cell
def _(CHECK_BASIS, CRITERIA, mo, observed, pd, person):
    trail = pd.DataFrame()
    if person is not None:
        trail = observed[observed["person_id"].astype(str) == person.value].sort_values(
            "check_date"
        )
    columns = [
        "check_date",
        "check_basis",
        "criteria_any_met",
        "criteria_met",
        "lookback_start_12",
        "lookback_end",
        "lookback_start_60",
        "mobility_inpatient_claim_count",
        "mobility_other_service_date_count",
        "frailty_dme_service_date_count",
        "unplanned_admission_count",
        "snf_days",
        "has_esrd",
        "ad_risk_score",
        "esrd_risk_score",
        "kim_frailty_score",
        "risk_score_status",
    ]
    columns.extend(check_key for _, check_key, _ in CRITERIA)
    present = [column for column in dict.fromkeys(columns) if column in trail.columns]
    shown = trail[present].copy() if present else trail
    if len(shown) and "check_basis" in shown.columns:
        shown["check_basis"] = shown["check_basis"].map(
            lambda value: CHECK_BASIS.get(value, value)
        )
    heading = person.value if person is not None else "Beneficiary"
    body = shown if person is not None else mo.md("No beneficiaries in this filter.")
    detail = mo.vstack([mo.md(f"### {heading}"), body])
    detail  # pragma: no cover
    return  # pragma: no cover


if __name__ == "__main__":  # pragma: no cover
    app.run()
