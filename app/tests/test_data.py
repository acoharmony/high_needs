"""Branch coverage for the mart reader."""

from __future__ import annotations

from datetime import date
from pathlib import Path

import duckdb
import pandas as pd
import pytest

import data
from data import (
    CRITERIA,
    checks_by_date,
    connect,
    criterion_counts,
    filter_codes,
    filter_population,
    is_demo_database,
    load_beneficiaries,
    load_checks,
    load_code_list,
    package_root,
    package_version,
    population_summary,
    resolve_database,
)

FLAGS = [key for key, _, _ in CRITERIA]
CHECK_FLAGS = [column for _, column, _ in CRITERIA]


def _write_project(directory: Path, body: str) -> None:
    directory.mkdir(parents=True, exist_ok=True)
    (directory / "dbt_project.yml").write_text(body)


def _beneficiary_frame(person_id: str, high_needs: bool | None = True) -> str:
    flags = ", ".join(f"false as {key}" for key in FLAGS)
    flag = "null" if high_needs is None else str(high_needs).lower()
    return f"""
        select
            '{person_id}' as person_id
            , 'cclf' as data_source
            , {flag} as high_needs
            , {flags}
            , timestamp '2027-01-01 00:00:00' as first_high_needs_check_date
            , 2027 as performance_year
    """


def _check_frame(include_optional: bool) -> str:
    flags = ", ".join(f"false as {column}" for column in CHECK_FLAGS)
    optional = ""
    if include_optional:
        optional = """
            , true as has_esrd
            , date '2025-11-01' as lookback_start_12
            , date '2021-11-01' as lookback_start_60
            , date '2026-10-31' as lookback_end
        """
    return f"""
        select
            'p' as person_id
            , 'cclf' as data_source
            , date '2027-01-01' as check_date
            , false as criteria_any_met
            , {flags}
            {optional}
    """


def test_package_version_reads_quotes_and_falls_back(monkeypatch, tmp_path: Path) -> None:
    assert package_version() == "0.1.0"

    quoted = tmp_path / "quoted"
    _write_project(quoted, "name: high_needs\nversion: '0.2.0'\n")
    monkeypatch.setattr(data, "package_root", lambda: quoted)
    assert package_version() == "0.2.0"

    missing = tmp_path / "missing"
    _write_project(missing, "name: high_needs\nconfig-version: 2\n")
    monkeypatch.setattr(data, "package_root", lambda: missing)
    assert package_version() == "unknown"


def test_package_root_is_the_repository() -> None:
    assert (package_root() / "dbt_project.yml").is_file()


def test_resolve_database_branches(monkeypatch, tmp_path: Path) -> None:
    present = tmp_path / "mounted.duckdb"
    present.write_bytes(b"")
    monkeypatch.setenv("HIGH_NEEDS_DUCKDB", str(present))
    assert resolve_database() == present

    monkeypatch.setenv("HIGH_NEEDS_DUCKDB", str(tmp_path / "missing.duckdb"))
    with pytest.raises(FileNotFoundError, match="does not exist"):
        resolve_database()

    monkeypatch.delenv("HIGH_NEEDS_DUCKDB", raising=False)
    demo = Path("/opt/high_needs/demo.duckdb")
    integration = package_root() / "integration_tests" / "high_needs_integration.duckdb"

    monkeypatch.setattr(Path, "is_file", lambda self: self == demo)
    assert resolve_database() == demo

    monkeypatch.setattr(Path, "is_file", lambda self: self == integration)
    assert resolve_database() == integration

    monkeypatch.setattr(Path, "is_file", lambda self: False)
    with pytest.raises(FileNotFoundError, match="No High Needs DuckDB"):
        resolve_database()


def test_is_demo_database() -> None:
    assert is_demo_database(Path("/opt/high_needs/demo.duckdb"))
    assert is_demo_database(Path("high_needs_integration.duckdb"))
    assert not is_demo_database(Path("/data/warehouse.duckdb"))


def test_connect_opens_read_only(monkeypatch, fixture_db: Path) -> None:
    monkeypatch.setenv("HIGH_NEEDS_DUCKDB", str(fixture_db))
    connection = connect()
    try:
        assert connection.execute("select 1").fetchone()[0] == 1
    finally:
        connection.close()
    explicit = connect(fixture_db)
    explicit.close()


def test_relation_ranking_and_rejected_identifiers(tmp_path: Path) -> None:
    path = tmp_path / "ranked.duckdb"
    connection = duckdb.connect(str(path))
    connection.execute("create schema high_needs")
    connection.execute("create schema main_high_needs")
    connection.execute('create schema "bad-name"')
    connection.execute(
        f"create table high_needs.beneficiary as {_beneficiary_frame('from_high_needs')}"
    )
    connection.execute(
        f"create table main.beneficiary as {_beneficiary_frame('from_main')}"
    )
    connection.execute(
        "create table main_high_needs.criteria_by_check as "
        + _check_frame(include_optional=True)
    )
    connection.execute(
        f"create table main.criteria_by_check as {_check_frame(include_optional=False)}"
    )
    connection.execute(
        'create table "bad-name".high_needs__mobility_icd10 as '
        "select 'G35' as icd10_code, 'group' as category"
    )
    connection.close()

    people = load_beneficiaries(path)
    assert set(people["person_id"]) == {"from_high_needs"}
    assert people["high_needs"].tolist() == [True]
    assert people["first_high_needs_check_date"].tolist() == [date(2027, 1, 1)]

    checks = load_checks(path)
    assert checks["has_esrd"].tolist() == [True]
    assert checks["lookback_end"].tolist() == [date(2026, 10, 31)]

    with pytest.raises(ValueError, match="Unsafe SQL identifier"):
        load_code_list("mobility", path)


def test_main_schema_used_when_package_schema_is_absent(tmp_path: Path) -> None:
    path = tmp_path / "main_only.duckdb"
    connection = duckdb.connect(str(path))
    connection.execute(
        "create table beneficiary as "
        + _beneficiary_frame("from_main", high_needs=None).replace(
            "timestamp '2027-01-01 00:00:00' as first_high_needs_check_date\n"
            "            , 2027 as performance_year",
            "cast(null as date) as ignored_date",
        )
    )
    connection.execute(
        "create table criteria_by_check as " + _check_frame(include_optional=False)
    )
    connection.execute(
        "create table high_needs__frailty_hcpcs as "
        "select 'E1035' as hcpcs_code, 'Hospital Beds' as category, "
        "'hospital bed' as long_descriptor"
    )
    connection.close()

    people = load_beneficiaries(path)
    assert people["person_id"].tolist() == ["from_main"]
    assert people["high_needs"].tolist() == [False]
    assert "first_high_needs_check_date" not in people.columns

    checks = load_checks(path)
    assert "has_esrd" not in checks.columns
    assert "lookback_end" not in checks.columns
    frailty = load_code_list("frailty", path)
    assert frailty["hcpcs_code"].tolist() == ["E1035"]


def test_missing_relation_and_columns(tmp_path: Path) -> None:
    empty = tmp_path / "empty.duckdb"
    duckdb.connect(str(empty)).close()
    with pytest.raises(LookupError, match="not in this DuckDB"):
        load_beneficiaries(empty)

    thin = tmp_path / "thin.duckdb"
    connection = duckdb.connect(str(thin))
    connection.execute("create table beneficiary as select 'p' as person_id")
    connection.execute(
        "create table criteria_by_check as select 'p' as person_id, date '2027-01-01' as check_date"
    )
    connection.close()
    with pytest.raises(LookupError, match="beneficiary is missing"):
        load_beneficiaries(thin)
    with pytest.raises(LookupError, match="criteria_by_check is missing"):
        load_checks(thin)
    with pytest.raises(KeyError):
        load_code_list("other", thin)


def test_population_filters_and_summary() -> None:
    people = pd.DataFrame(
        {
            "person_id": ["a", "b", "c"],
            "data_source": ["cclf", "cclf", "other"],
            "high_needs": [True, False, True],
            "performance_year": [2027, pd.NA, 2027],
        }
    )
    checks = pd.DataFrame(
        {
            "person_id": ["a", "b", "c", "a"],
            "data_source": ["cclf", "cclf", "other", "cclf"],
            "check_date": [date(2027, 4, 1), date(2027, 1, 1), None, date(2027, 1, 1)],
            "criteria_any_met": [True, False, False, True],
        }
    )
    everyone, every_check = filter_population(people, checks, None, "all")
    assert len(everyone) == 3
    assert len(every_check) == 4

    high, high_checks = filter_population(people, checks, ["cclf"], "high_needs")
    assert high["person_id"].tolist() == ["a"]
    assert set(high_checks["person_id"]) == {"a"}

    low, low_checks = filter_population(people, checks, ["cclf", "other"], "not_high_needs")
    assert low["person_id"].tolist() == ["b"]
    assert low_checks["person_id"].tolist() == ["b"]

    summary = population_summary(people, checks)
    assert summary["aligned"] == 3
    assert summary["high_needs"] == 2
    assert summary["not_high_needs"] == 1
    assert summary["rate"] == pytest.approx(2 / 3)
    assert summary["checks"] == 4
    assert summary["performance_years"] == [2027]
    assert summary["check_dates"] == [date(2027, 1, 1), date(2027, 4, 1)]

    no_year = people.drop(columns=["performance_year"])
    assert population_summary(no_year, checks)["performance_years"] == []

    empty_people = people.iloc[0:0]
    empty_checks = checks.iloc[0:0]
    empty = population_summary(empty_people, empty_checks)
    assert empty == {
        "aligned": 0,
        "high_needs": 0,
        "not_high_needs": 0,
        "rate": 0.0,
        "checks": 0,
        "performance_years": [],
        "check_dates": [],
    }


def test_criterion_counts_and_checks_by_date() -> None:
    sticky = pd.DataFrame([{key: key == "dme_frailty" for key in FLAGS}])
    on_check = pd.DataFrame(
        [{column: column == "criterion_snf_45_days" for column in CHECK_FLAGS}]
    )
    sticky_counts = criterion_counts(sticky, on_check=False).set_index("key")
    assert sticky_counts.loc["dme_frailty", "beneficiaries"] == 1
    assert sticky_counts.loc["snf_45_days", "beneficiaries"] == 0
    check_counts = criterion_counts(on_check, on_check=True).set_index("key")
    assert check_counts.loc["snf_45_days", "beneficiaries"] == 1

    empty = criterion_counts(sticky.iloc[0:0], on_check=False)
    assert empty["beneficiaries"].sum() == 0
    assert list(checks_by_date(pd.DataFrame()).columns) == ["check_date", "observed", "met"]

    grouped = checks_by_date(
        pd.DataFrame(
            {
                "check_date": [date(2027, 4, 1), date(2027, 1, 1), date(2027, 1, 1)],
                "person_id": ["a", "a", "b"],
                "criteria_any_met": [False, True, False],
            }
        )
    )
    assert grouped["check_date"].tolist() == [date(2027, 1, 1), date(2027, 4, 1)]
    assert grouped["observed"].tolist() == [2, 1]
    assert grouped["met"].tolist() == [1, 0]


def test_filter_codes() -> None:
    mobility = pd.DataFrame(
        {
            "icd10_code": ["G800", "I5084"],
            "category": ["Cerebral Palsy", "Heart Failure"],
        }
    )
    assert filter_codes(mobility, "  ").equals(mobility)
    assert filter_codes(mobility, "g80.0")["icd10_code"].tolist() == ["G800"]
    assert filter_codes(mobility, "heart")["category"].tolist() == ["Heart Failure"]
    assert filter_codes(mobility, "missing").empty

    frailty = pd.DataFrame(
        {
            "hcpcs_code": ["E1035"],
            "category": ["Hospital Beds"],
            "long_descriptor": ["Hospital bed, total electric"],
        }
    )
    assert filter_codes(frailty, "e10 35")["hcpcs_code"].tolist() == ["E1035"]
    assert filter_codes(frailty, "electric")["hcpcs_code"].tolist() == ["E1035"]
    assert filter_codes(frailty, "wheelchair").empty
