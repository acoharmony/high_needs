"""Run the jinja branches the default integration build does not compile."""

from __future__ import annotations

import os
import subprocess
import sys
from pathlib import Path

import duckdb
import pandas as pd
import pytest

ROOT = Path(__file__).resolve().parents[2]
INTEGRATION = ROOT / "integration_tests"
DBT = Path(sys.executable).with_name("dbt")


def _build(database: Path, variables: str, *, exclude_default_assertions: bool = False) -> None:
    if not (INTEGRATION / "dbt_packages").is_dir():
        subprocess.run(
            [str(DBT), "deps", "--profiles-dir", "profiles"],
            cwd=INTEGRATION,
            check=True,
        )
    env = os.environ.copy()
    env["HIGH_NEEDS_DUCKDB"] = str(database)
    command = [
        str(DBT),
        "build",
        "--profiles-dir",
        "profiles",
        "--no-partial-parse",
        "--vars",
        variables,
    ]
    if exclude_default_assertions:
        command.extend(["--exclude", "assert_high_needs_identification"])
    result = subprocess.run(
        command,
        cwd=INTEGRATION,
        env=env,
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        raise AssertionError(result.stdout + "\n" + result.stderr)


def _frame(database: Path, schema: str, table: str) -> pd.DataFrame:
    connection = duckdb.connect(str(database), read_only=True)
    try:
        return connection.execute(f'select * from "{schema}"."{table}"').df()
    finally:
        connection.close()


def _high_needs(database: Path) -> set[str]:
    people = _frame(database, "main_high_needs", "beneficiary")
    return set(people.loc[people["high_needs"], "person_id"])


CALCULATED_HIGH_NEEDS = {
    "inpatient_mobility",
    "two_dates_mobility",
    "one_date_mobility",
    "frailty_dme",
    "snf_50",
    "snf_10",
    "esrd_high",
    "kim_below",
    "july_only",
}


def test_null_override_calculates_risk_scores(tmp_path: Path) -> None:
    sample = tmp_path / "sample.duckdb"
    calculated = tmp_path / "calculated.duckdb"
    _build(
        sample,
        "{high_needs_risk_scores_override: null, high_needs_include_sample_scores: true}",
        exclude_default_assertions=True,
    )
    _build(
        calculated,
        "{high_needs_risk_scores_override: null, high_needs_include_sample_scores: false}",
        exclude_default_assertions=True,
    )

    assert _high_needs(sample) == CALCULATED_HIGH_NEEDS
    assert _high_needs(calculated) == CALCULATED_HIGH_NEEDS
    checks = _frame(calculated, "main_high_needs", "criteria_by_check")
    january = checks[
        (checks["person_id"] == "high_risk")
        & (checks["check_date"].astype(str).str.startswith("2027-01-01"))
    ]
    assert january["risk_score_status"].tolist() == ["supplied"]
    assert january["ad_risk_score"].iloc[0] == pytest.approx(0.345)
    assert january["esrd_risk_score"].iloc[0] == pytest.approx(0.569)
    assert january["kim_frailty_score"].iloc[0] == pytest.approx(0.10288)


def test_april_alignment_skips_the_january_check(tmp_path: Path) -> None:
    database = tmp_path / "april.duckdb"
    _build(
        database,
        "{high_needs_alignment_month: 4}",
        exclude_default_assertions=True,
    )
    checks = _frame(database, "main_high_needs", "criteria_by_check")
    check_dates = set(pd.to_datetime(checks["check_date"]).dt.strftime("%Y-%m-%d"))
    assert check_dates == {"2027-04-01", "2027-07-01"}
    april = checks[pd.to_datetime(checks["check_date"]).dt.strftime("%Y-%m-%d") == "2027-04-01"]
    july = checks[pd.to_datetime(checks["check_date"]).dt.strftime("%Y-%m-%d") == "2027-07-01"]
    assert set(april["check_basis"]) == {"alignment_effective_check"}
    assert set(july["check_basis"]) == {"observed_quarterly_check"}
    april_row = april.iloc[0]
    assert str(april_row["lookback_end"]).startswith("2027-01-31")
    assert str(april_row["lookback_start_12"]).startswith("2026-02-01")
    assert str(april_row["lookback_start_60"]).startswith("2022-02-01")
    # July's lookback reaches the March 2027 claim, so july_only qualifies.
    # Scores that exist only on the January check do not, and the two unplanned
    # admissions are both before the April lookback starts.
    assert _high_needs(database) == {
        "inpatient_mobility",
        "two_dates_mobility",
        "frailty_dme",
        "snf_50",
        "july_only",
    }
