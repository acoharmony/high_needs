"""The fixture mart still identifies the thirteen-person cohort."""

from __future__ import annotations

from datetime import date

from data import (
    filter_population,
    load_beneficiaries,
    load_checks,
    load_code_list,
    population_summary,
)

HIGH_NEEDS = {
    "inpatient_mobility",
    "two_dates_mobility",
    "frailty_dme",
    "snf_50",
    "unplanned_two",
    "high_risk",
    "esrd_high",
    "kim",
    "july_only",
}
NOT_HIGH_NEEDS = {
    "one_date_mobility",
    "snf_10",
    "kim_below",
    "feed_coverage",
}


def test_fixture_mart(fixture_db) -> None:
    people = load_beneficiaries(fixture_db)
    checks = load_checks(fixture_db)
    summary = population_summary(people, checks)

    assert set(people["person_id"]) == HIGH_NEEDS | NOT_HIGH_NEEDS
    assert set(people.loc[people["high_needs"], "person_id"]) == HIGH_NEEDS
    assert summary["aligned"] == 13
    assert summary["high_needs"] == 9
    assert summary["checks"] == 39
    assert date(2027, 10, 1) not in set(checks["check_date"])
    assert set(summary["check_dates"]) == {
        date(2027, 1, 1),
        date(2027, 4, 1),
        date(2027, 7, 1),
    }

    def row(person_id: str):
        return people.loc[people["person_id"] == person_id].iloc[0]

    inpatient = row("inpatient_mobility")
    assert inpatient["mobility_impairment"]
    assert not inpatient["dme_frailty"]
    january = checks[
        (checks["person_id"] == "inpatient_mobility")
        & (checks["check_date"] == date(2027, 1, 1))
    ].iloc[0]
    assert january["criteria_met"] == "mobility_impairment"
    assert january["risk_score_status"] == "not_supplied"
    assert january["lookback_start_12"] == date(2025, 11, 1)
    assert january["lookback_end"] == date(2026, 10, 31)

    assert row("esrd_high")["esrd_risk_score"]
    assert not row("esrd_high")["ad_or_concurrent_risk_score"]
    assert row("high_risk")["ad_or_concurrent_risk_score"]
    assert not row("high_risk")["esrd_risk_score"]
    supplied = checks[
        (checks["person_id"] == "high_risk") & (checks["check_date"] == date(2027, 1, 1))
    ].iloc[0]
    assert supplied["risk_score_status"] == "supplied"
    assert row("july_only")["first_high_needs_check_date"] == date(2027, 7, 1)
    assert row("two_dates_mobility")["first_high_needs_check_date"] == date(2027, 1, 1)
    assert row("two_dates_mobility")["high_needs"]
    assert not row("one_date_mobility")["high_needs"]
    assert not row("snf_10")["snf_45_days"]
    assert row("snf_50")["snf_45_days"]
    assert row("kim")["claims_frailty_index"]
    assert not row("kim_below")["claims_frailty_index"]
    assert not row("kim_below")["high_needs"]

    narrowed, narrowed_checks = filter_population(people, checks, ["cclf"], "high_needs")
    assert len(narrowed) == 9
    assert narrowed_checks["person_id"].nunique() == 9

    mobility = load_code_list("mobility", fixture_db)
    frailty = load_code_list("frailty", fixture_db)
    assert len(mobility) >= 600
    assert len(frailty) >= 60
    assert (mobility["icd10_code"] == "G35").any()
    assert (frailty["hcpcs_code"] == "E1035").any()
