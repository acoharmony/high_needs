"""Streamlit review paths, including empty filters and a missing mart."""

from __future__ import annotations

import os
import shutil
from datetime import date
from pathlib import Path

import duckdb
import pandas as pd
from streamlit.testing.v1 import AppTest

from data import CRITERIA
from streamlit_app import _code_list_label, _display_checks, _person_table, cached_codes, cached_mart

APP = Path(__file__).resolve().parents[1] / "streamlit_app.py"


def _app(script, timeout: int = 30) -> AppTest:
    app = AppTest.from_function(script, default_timeout=timeout)
    app.run()
    assert not app.exception, app.exception
    return app


def test_code_list_labels() -> None:
    assert "Table B.1" in _code_list_label("mobility")
    assert "Table B.2" in _code_list_label("frailty")


def test_display_and_person_tables() -> None:
    check_key = CRITERIA[0][1]
    full = pd.DataFrame(
        {
            "check_date": [date(2027, 1, 1)],
            "check_basis": ["alignment_effective_check"],
            "criteria_any_met": [True],
            check_key: [True],
        }
    )
    shown = _display_checks(full)
    assert shown["Basis"].tolist() == ["Alignment check"]
    assert "Mobility impairment" in shown.columns
    assert _display_checks(full.assign(check_basis="custom_basis"))["Basis"].tolist() == [
        "custom_basis"
    ]

    partial = _display_checks(pd.DataFrame({"criteria_any_met": [False]}))
    assert "Basis" not in partial.columns
    assert "Mobility impairment" not in partial.columns

    people = pd.DataFrame(
        {
            "person_id": ["b", "a"],
            "high_needs": [False, True],
            "data_source": ["cclf", "cclf"],
        }
    )
    table = _person_table(people)
    assert table["Person"].tolist() == ["a", "b"]
    assert "Member" not in table.columns


def test_section_empty_and_populated_states() -> None:
    def empty_overview() -> None:
        import pandas as pd

        from streamlit_app import _overview

        _overview(
            pd.DataFrame({"high_needs": []}),
            pd.DataFrame(columns=["check_date", "criteria_any_met"]),
            {
                "aligned": 0,
                "high_needs": 0,
                "rate": 0.0,
                "checks": 0,
                "performance_years": [],
            },
        )

    def empty_criteria() -> None:
        import pandas as pd

        from streamlit_app import _criteria

        _criteria(pd.DataFrame(columns=["check_date"]), {"check_dates": []})

    def empty_people() -> None:
        import pandas as pd

        from streamlit_app import _beneficiaries

        _beneficiaries(pd.DataFrame(), pd.DataFrame())

    def populated_criteria() -> None:
        from datetime import date

        import pandas as pd

        from data import CRITERIA
        from streamlit_app import _criteria

        observed = pd.DataFrame(
            {
                "person_id": ["a"],
                "data_source": ["cclf"],
                "check_date": [date(2027, 1, 1)],
                "check_basis": ["observed_quarterly_check"],
                "criteria_any_met": [True],
                "criteria_met": ["mobility_impairment"],
                "lookback_start_12": [date(2025, 11, 1)],
                "lookback_start_60": [date(2021, 11, 1)],
                "lookback_end": [date(2026, 10, 31)],
                **{column: [True] for _, column, _ in CRITERIA},
            }
        )
        _criteria(observed, {"check_dates": [date(2027, 1, 1)]})

    def missed_check() -> None:
        from datetime import date

        import pandas as pd

        from data import CRITERIA
        from streamlit_app import _criteria

        observed = pd.DataFrame(
            {
                "check_date": [date(2027, 1, 1)],
                "criteria_any_met": [True],
                **{column: [False] for _, column, _ in CRITERIA},
            }
        )
        _criteria(observed, {"check_dates": [date(2027, 4, 1)]})

    def one_beneficiary() -> None:
        from datetime import date

        import pandas as pd

        from data import CRITERIA
        from streamlit_app import _beneficiaries

        people = pd.DataFrame(
            {
                "person_id": ["a"],
                "member_id": ["mbi-a"],
                "data_source": ["cclf"],
                "high_needs": [True],
                "first_high_needs_check_date": [date(2027, 1, 1)],
                "criteria_met_at_first_check": ["mobility_impairment"],
                "checks_evaluated": [1],
                **{key: [True] for key, _, _ in CRITERIA},
            }
        )
        observed = pd.DataFrame(
            {
                "person_id": ["a"],
                "data_source": ["cclf"],
                "check_date": [date(2027, 1, 1)],
                "check_basis": ["alignment_effective_check"],
                "criteria_any_met": [True],
                **{column: [True] for _, column, _ in CRITERIA},
            }
        )
        _beneficiaries(people, observed)

    def with_year() -> None:
        from datetime import date

        import pandas as pd

        from data import CRITERIA
        from streamlit_app import _overview

        _overview(
            pd.DataFrame(
                {
                    "high_needs": [True],
                    **{key: [False] for key, _, _ in CRITERIA},
                }
            ),
            pd.DataFrame(
                {
                    "check_date": [date(2027, 1, 1)],
                    "person_id": ["a"],
                    "criteria_any_met": [True],
                }
            ),
            {
                "aligned": 1,
                "high_needs": 1,
                "rate": 1.0,
                "checks": 1,
                "performance_years": [2027],
            },
        )

    empty = _app(empty_criteria)
    assert any("No checks" in item.value for item in empty.info)
    _app(empty_overview)
    _app(empty_people)
    populated = _app(populated_criteria)
    assert populated.metric[0].value.startswith("1 of 1")
    missed = _app(missed_check)
    assert any("No beneficiaries" in item.value for item in missed.info)
    beneficiary = _app(one_beneficiary)
    assert beneficiary.selectbox[0].value == "a · cclf"
    year = _app(with_year)
    assert any("2027" in item.value for item in year.caption)


def test_cached_readers_and_missing_code_list(fixture_db: Path, tmp_path: Path) -> None:
    people, checks = cached_mart(str(fixture_db), fixture_db.stat().st_mtime_ns)
    assert len(people) == 13
    assert len(checks) == 39
    mobility = cached_codes(str(fixture_db), fixture_db.stat().st_mtime_ns, "mobility")
    assert len(mobility) >= 600

    bare = tmp_path / "bare.duckdb"
    shutil.copy(fixture_db, bare)
    connection = duckdb.connect(str(bare))
    connection.execute("drop table high_needs__mobility_icd10")
    connection.execute("drop table high_needs__frailty_hcpcs")
    connection.close()

    database = str(bare)
    mtime_ns = bare.stat().st_mtime_ns

    def missing_codes() -> None:
        import os

        from streamlit_app import _code_lists

        _code_lists(os.environ["HIGH_NEEDS_BARE_DB"], int(os.environ["HIGH_NEEDS_BARE_MTIME"]))

    os.environ["HIGH_NEEDS_BARE_DB"] = database
    os.environ["HIGH_NEEDS_BARE_MTIME"] = str(mtime_ns)
    try:
        missing = _app(missing_codes)
    finally:
        os.environ.pop("HIGH_NEEDS_BARE_DB", None)
        os.environ.pop("HIGH_NEEDS_BARE_MTIME", None)
    assert any("not in this DuckDB" in item.value for item in missing.info)


def _main(database: str | None) -> AppTest:
    previous = os.environ.get("HIGH_NEEDS_DUCKDB")
    if database is None:
        os.environ.pop("HIGH_NEEDS_DUCKDB", None)
    else:
        os.environ["HIGH_NEEDS_DUCKDB"] = database

    def script() -> None:
        import streamlit_app

        streamlit_app.main()

    try:
        app = AppTest.from_function(script, default_timeout=60)
        app.run()
        return app
    finally:
        if previous is None:
            os.environ.pop("HIGH_NEEDS_DUCKDB", None)
        else:
            os.environ["HIGH_NEEDS_DUCKDB"] = previous


def test_main_demo_mounted_and_failures(fixture_db: Path, tmp_path: Path) -> None:
    demo = _main(str(fixture_db))
    assert not demo.exception, demo.exception
    assert "High Needs" in [item.value for item in demo.title]
    assert len(demo.metric) >= 4
    assert any("Demonstration mart" in item.value for item in demo.sidebar.caption)

    status = next(item for item in demo.sidebar.radio if item.label == "Status")
    status.set_value("Not high needs").run()
    assert not demo.exception, demo.exception
    demo.sidebar.multiselect[0].set_value([]).run()
    assert any("No beneficiaries" in item.value for item in demo.info)
    assert any("No checks" in item.value for item in demo.info)

    fresh = _main(str(fixture_db))
    code_list = next(item for item in fresh.radio if item.label == "List")
    code_list.set_value("frailty").run()
    query = next(item for item in fresh.text_input if item.label == "Code or category")
    query.set_value("hospital bed").run()
    assert not fresh.exception, fresh.exception
    assert any("codes" in item.value for item in fresh.caption)

    mounted_path = tmp_path / "warehouse.duckdb"
    shutil.copy(fixture_db, mounted_path)
    mounted = _main(str(mounted_path))
    assert not mounted.exception, mounted.exception
    assert any("mounted database" in item.value for item in mounted.sidebar.caption)

    missing = _main(str(tmp_path / "missing.duckdb"))
    assert any("does not exist" in item.value for item in missing.error)

    empty = tmp_path / "empty.duckdb"
    duckdb.connect(str(empty)).close()
    lookup = _main(str(empty))
    assert any("not in this DuckDB" in item.value for item in lookup.error)

    checks = [item for item in fresh.selectbox if item.label == "Check"]
    beneficiaries = [item for item in fresh.selectbox if item.label == "Beneficiary"]
    assert checks and beneficiaries
    checks[0].set_value(checks[0].options[-1]).run()
    beneficiaries[0].set_value(beneficiaries[0].options[-1]).run()
    assert not fresh.exception, fresh.exception
