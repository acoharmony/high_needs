"""Shared paths for the review-app tests."""

from __future__ import annotations

import os
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[2]


@pytest.fixture(scope="session")
def fixture_db() -> Path:
    override = os.environ.get("HIGH_NEEDS_DUCKDB")
    path = (
        Path(override)
        if override
        else ROOT / "integration_tests" / "high_needs_integration.duckdb"
    )
    if not path.is_file():
        pytest.fail(
            f"No High Needs mart at {path}. Build it with dbt build in integration_tests."
        )
    return path
