"""Read the High Needs mart from the DuckDB file this package builds."""

from __future__ import annotations

import os
import re
from pathlib import Path

import duckdb
import pandas as pd

# Beneficiary flag, check-level flag, label. Order matches the methodology.
CRITERIA = (
    ("mobility_impairment", "criterion_mobility_impairment", "Mobility impairment"),
    ("dme_frailty", "criterion_dme_frailty", "Frailty equipment"),
    ("claims_frailty_index", "criterion_claims_frailty_index", "Kim frailty index"),
    (
        "ad_or_concurrent_risk_score",
        "criterion_ad_or_concurrent_risk_score",
        "A&D risk",
    ),
    ("esrd_risk_score", "criterion_esrd_risk_score", "ESRD risk"),
    (
        "moderate_risk_plus_admissions",
        "criterion_moderate_risk_plus_admissions",
        "Moderate risk and admissions",
    ),
    ("snf_45_days", "criterion_snf_45_days", "SNF 45 days"),
)

CHECK_BASIS = {
    "alignment_effective_check": "Alignment check",
    "observed_quarterly_check": "Observed quarter",
}

_IDENT = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


def package_root() -> Path:
    return Path(__file__).resolve().parents[1]


def package_version() -> str:
    project = package_root() / "dbt_project.yml"
    for line in project.read_text().splitlines():
        if line.startswith("version:"):
            return line.split(":", 1)[1].strip().strip("'\"")
    return "unknown"


def resolve_database() -> Path:
    override = os.environ.get("HIGH_NEEDS_DUCKDB")
    if override:
        path = Path(override)
        if not path.is_file():
            raise FileNotFoundError(f"HIGH_NEEDS_DUCKDB does not exist: {path}")
        return path
    for candidate in (
        Path("/opt/high_needs/demo.duckdb"),
        package_root() / "integration_tests" / "high_needs_integration.duckdb",
    ):
        if candidate.is_file():
            return candidate
    raise FileNotFoundError(
        "No High Needs DuckDB found. Set HIGH_NEEDS_DUCKDB or build integration_tests."
    )


def is_demo_database(path: Path) -> bool:
    return path.name in {"demo.duckdb", "high_needs_integration.duckdb"}


def connect(path: Path | None = None) -> duckdb.DuckDBPyConnection:
    database = path or resolve_database()
    return duckdb.connect(str(database), read_only=True)


def _quote(name: str) -> str:
    if not _IDENT.fullmatch(name):
        raise ValueError(f"Unsafe SQL identifier: {name}")
    return f'"{name}"'


def _find_relation(connection: duckdb.DuckDBPyConnection, table: str) -> str:
    rows = connection.execute(
        """
        select table_schema, table_name
        from information_schema.tables
        where lower(table_name) = lower(?)
          and table_type in ('BASE TABLE', 'VIEW')
        """,
        [table],
    ).fetchall()
    if not rows:
        raise LookupError(f"Table {table} is not in this DuckDB file.")

    def rank(schema: str) -> tuple[int, str]:
        if schema == "high_needs" or schema.endswith("_high_needs"):
            return (0, schema)
        return (1, schema)

    schema, name = sorted(rows, key=lambda row: rank(row[0]))[0]
    return f"{_quote(schema)}.{_quote(name)}"


def _as_bool(frame: pd.DataFrame, columns: list[str]) -> None:
    for column in columns:
        if column in frame.columns:
            values = frame[column].astype("boolean")
            frame[column] = values.fillna(False).astype(bool)


def _as_date(frame: pd.DataFrame, columns: list[str]) -> None:
    for column in columns:
        if column in frame.columns:
            frame[column] = pd.to_datetime(frame[column]).dt.date


def load_beneficiaries(path: Path | None = None) -> pd.DataFrame:
    database = path or resolve_database()
    connection = connect(database)
    try:
        relation = _find_relation(connection, "beneficiary")
        frame = connection.execute(f"select * from {relation}").df()
    finally:
        connection.close()
    flags = [key for key, _, _ in CRITERIA]
    required = ["person_id", "data_source", "high_needs", *flags]
    missing = [column for column in required if column not in frame.columns]
    if missing:
        raise LookupError(f"beneficiary is missing columns: {', '.join(missing)}")
    _as_bool(frame, ["high_needs", *flags])
    _as_date(frame, ["first_high_needs_check_date"])
    return frame


def load_checks(path: Path | None = None) -> pd.DataFrame:
    database = path or resolve_database()
    connection = connect(database)
    try:
        relation = _find_relation(connection, "criteria_by_check")
        frame = connection.execute(f"select * from {relation}").df()
    finally:
        connection.close()
    flags = [column for _, column, _ in CRITERIA]
    required = ["person_id", "data_source", "check_date", "criteria_any_met", *flags]
    missing = [column for column in required if column not in frame.columns]
    if missing:
        raise LookupError(
            f"criteria_by_check is missing columns: {', '.join(missing)}"
        )
    _as_bool(frame, ["criteria_any_met", "has_esrd", *flags])
    _as_date(
        frame,
        ["check_date", "lookback_start_12", "lookback_start_60", "lookback_end"],
    )
    return frame


def load_code_list(kind: str, path: Path | None = None) -> pd.DataFrame:
    table = {
        "mobility": "high_needs__mobility_icd10",
        "frailty": "high_needs__frailty_hcpcs",
    }[kind]
    database = path or resolve_database()
    connection = connect(database)
    try:
        relation = _find_relation(connection, table)
        return connection.execute(f"select * from {relation}").df()
    finally:
        connection.close()


def filter_population(
    beneficiaries: pd.DataFrame,
    checks: pd.DataFrame,
    sources: list[str] | None,
    status: str,
) -> tuple[pd.DataFrame, pd.DataFrame]:
    people = beneficiaries
    observed = checks
    if sources is not None:
        people = people[people["data_source"].isin(sources)]
        observed = observed[observed["data_source"].isin(sources)]
    if status == "high_needs":
        people = people[people["high_needs"]]
    elif status == "not_high_needs":
        people = people[~people["high_needs"]]
    keys = people[["person_id", "data_source"]].drop_duplicates()
    observed = observed.merge(keys, on=["person_id", "data_source"], how="inner")
    return people.reset_index(drop=True), observed.reset_index(drop=True)


def population_summary(beneficiaries: pd.DataFrame, checks: pd.DataFrame) -> dict:
    aligned = int(len(beneficiaries))
    high = int(beneficiaries["high_needs"].sum()) if aligned else 0
    years: list[int] = []
    if aligned and "performance_year" in beneficiaries.columns:
        years = sorted(
            int(year) for year in beneficiaries["performance_year"].dropna().unique()
        )
    dates = sorted(checks["check_date"].dropna().unique()) if len(checks) else []
    return {
        "aligned": aligned,
        "high_needs": high,
        "not_high_needs": aligned - high,
        "rate": (high / aligned) if aligned else 0.0,
        "checks": int(len(checks)),
        "performance_years": years,
        "check_dates": dates,
    }


def criterion_counts(frame: pd.DataFrame, on_check: bool) -> pd.DataFrame:
    rows = []
    for key, check_key, label in CRITERIA:
        column = check_key if on_check else key
        met = int(frame[column].sum()) if len(frame) else 0
        rows.append({"criterion": label, "key": key, "beneficiaries": met})
    return pd.DataFrame(rows)


def checks_by_date(checks: pd.DataFrame) -> pd.DataFrame:
    if checks.empty:
        return pd.DataFrame(columns=["check_date", "observed", "met"])
    grouped = checks.groupby("check_date", as_index=False).agg(
        observed=("person_id", "size"),
        met=("criteria_any_met", "sum"),
    )
    grouped["met"] = grouped["met"].astype(int)
    grouped["observed"] = grouped["observed"].astype(int)
    return grouped.sort_values("check_date").reset_index(drop=True)


def filter_codes(frame: pd.DataFrame, query: str) -> pd.DataFrame:
    text = query.strip()
    if not text:
        return frame
    code_column = "icd10_code" if "icd10_code" in frame.columns else "hcpcs_code"
    needle = text.upper().replace(".", "").replace(" ", "")
    normalized = (
        frame[code_column]
        .astype(str)
        .str.upper()
        .str.replace(".", "", regex=False)
        .str.replace(" ", "", regex=False)
    )
    matched = normalized.str.contains(needle, regex=False)
    matched = matched | frame["category"].astype(str).str.contains(
        text, case=False, regex=False
    )
    if "long_descriptor" in frame.columns:
        matched = matched | frame["long_descriptor"].fillna("").astype(str).str.contains(
            text, case=False, regex=False
        )
    return frame[matched].reset_index(drop=True)
