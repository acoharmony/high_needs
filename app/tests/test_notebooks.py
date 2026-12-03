"""Marimo notebooks on the fixture mart and on the branches the widgets hide."""

from __future__ import annotations

import shutil
from datetime import date

import pandas as pd

from notebooks import code_lists, identification


class _Value:
    def __init__(self, value: object) -> None:
        self.value = value


def _text(outputs: list) -> str:
    chunks: list[str] = []
    for output in outputs:
        chunks.append(str(getattr(output, "text", output)))
    return "\n".join(chunks)


def test_identification_notebook_defaults() -> None:
    outputs, defs = identification.app.run()
    text = _text(outputs)
    assert defs["summary"]["high_needs"] == 9
    assert defs["summary"]["aligned"] == 13
    assert "Demonstration mart" in text
    assert defs["person"].value


def test_identification_notebook_empty_filter_and_partial_trail() -> None:
    outputs, defs = identification.app.run(
        defs={
            "sources": [],
            "source_picker": _Value([]),
            "status_picker": _Value("Not high needs"),
        }
    )
    assert defs["summary"]["aligned"] == 0
    assert defs["person"] is None
    assert "No beneficiaries" in _text(outputs)

    outputs, _defs = identification.app.run(
        defs={
            "status": "all",
            "people": pd.DataFrame({"person_id": ["inpatient_mobility"]}),
            "observed": pd.DataFrame(
                {
                    "person_id": ["inpatient_mobility"],
                    "check_date": [date(2027, 1, 1)],
                    "criteria_any_met": [True],
                }
            ),
            "summary": {
                "aligned": 1,
                "high_needs": 1,
                "not_high_needs": 0,
                "rate": 1.0,
                "checks": 1,
                "performance_years": [2027],
                "check_dates": [date(2027, 1, 1)],
            },
            "year": "2027",
            "person_ids": ["inpatient_mobility"],
            "person": _Value("inpatient_mobility"),
        }
    )
    assert "inpatient_mobility" in _text(outputs)


def test_identification_notebook_mounted_database(fixture_db, tmp_path, monkeypatch) -> None:
    mounted = tmp_path / "warehouse.duckdb"
    shutil.copy(fixture_db, mounted)
    monkeypatch.setenv("HIGH_NEEDS_DUCKDB", str(mounted))
    outputs, defs = identification.app.run()
    assert defs["summary"]["checks"] == 39
    assert "mounted database" in _text(outputs)


def test_code_list_notebook_filters() -> None:
    outputs, defs = code_lists.app.run()
    assert len(defs["mobility"]) >= 600
    assert len(defs["frailty"]) >= 60
    assert "High Needs code lists" in _text(outputs)

    _, mobility_defs = code_lists.app.run(
        defs={
            "which": _Value("Mobility diagnoses"),
            "query": _Value("G80.0"),
        }
    )
    assert len(mobility_defs["matched"]) >= 1

    outputs, frailty_defs = code_lists.app.run(
        defs={
            "which": _Value("Frailty equipment"),
            "query": _Value("hospital bed"),
        }
    )
    assert len(frailty_defs["matched"]) >= 1
    assert "Equipment categories" in _text(outputs)
