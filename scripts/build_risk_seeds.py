#!/usr/bin/env python3
"""Write the risk-model seeds and hierarchy macro from the LEAD packaged tables.

The tables are the CMS and CMMI coefficient, hierarchy, and ICD-10 maps already
vendored for High Needs criteria 3, 4, 5, and 6. Re-run this when those tables change.
"""

from __future__ import annotations

import csv
from pathlib import Path

LEAD = Path("/home/kert/projects/lead/src/lead/_resources")
METHOD = LEAD / "gen/method"
KIM = LEAD / "arc/raw/kimpy24"
ROOT = Path(__file__).resolve().parents[1]
SEEDS = ROOT / "seeds"

V28_SEGMENTS = (
    "community_nondual_aged",
    "community_nondual_disabled",
    "community_fbdual_aged",
    "community_fbdual_disabled",
    "community_pbdual_aged",
    "community_pbdual_disabled",
)


def rows(path: Path) -> list[dict[str, str]]:
    with path.open(newline="") as handle:
        return list(csv.DictReader(handle))


def write_csv(path: Path, header: list[str], data: list[list[object]]) -> None:
    with path.open("w", newline="") as handle:
        writer = csv.writer(handle, lineterminator="\n")
        writer.writerow(header)
        writer.writerows(data)


def blank(value: str | None) -> str:
    return (value or "").strip()


def payment_hcc(variable: str) -> str:
    if len(variable) > 3 and variable.startswith("HCC") and variable[3:].isdigit():
        return variable[3:]
    return ""


def lt65_hcc(variable: str) -> str:
    prefix = "LT65_HCC"
    if variable.startswith(prefix) and variable[len(prefix) :].isdigit():
        return variable[len(prefix) :]
    return ""


def hierarchy_steps(path: Path, *, sort_parents: bool) -> list[tuple[int, list[int]]]:
    parsed = []
    for row in rows(path):
        parent = int(row["hcc"])
        dropped = [int(value) for value in row["drop_hccs"].split()] if blank(row["drop_hccs"]) else []
        parsed.append((parent, dropped))
    if sort_parents:
        parsed.sort(key=lambda item: item[0])
    return [(parent, dropped) for parent, dropped in parsed if dropped]


def icd_rows(path: Path, model: str, cc_column: str) -> tuple[list[list[object]], list[list[object]]]:
    codes: list[list[object]] = []
    ages: dict[str, tuple[str, str]] = {}
    for row in rows(path):
        code = blank(row["icd10_code"]).upper().replace(".", "")
        codes.append([model, code, int(row[cc_column])])
        if "mce_min_age" in row and blank(row["mce_min_age"]):
            ages[code] = (blank(row["mce_min_age"]), blank(row.get("mce_max_age")))
    return codes, [[model, code, low, high] for code, (low, high) in ages.items()]


def main() -> None:
    icd: list[list[object]] = []
    mce: list[list[object]] = []
    for model, path, column in (
        ("v28", METHOD / "hcc26_icd10_to_v28_cc.csv", "cc"),
        ("v24", METHOD / "hcc26_icd10_to_v24_cc.csv", "cc"),
        ("esrd", METHOD / "esrd23_icd10_to_esrd_v24_cc.csv", "esrd_v24_cc"),
    ):
        codes, ages = icd_rows(path, model, column)
        icd.extend(codes)
        mce.extend(ages)
    write_csv(SEEDS / "high_needs__icd_cc.csv", ["model", "icd10_code", "cc"], icd)
    write_csv(SEEDS / "high_needs__mce_age.csv", ["model", "icd10_code", "min_age", "max_age"], mce)

    edits = [
        [
            row["model"],
            blank(row["icd10_code"]).upper().replace(".", ""),
            blank(row["min_age"]),
            blank(row["max_age"]),
            blank(row["sex"]),
            int(row["cc"]),
        ]
        for row in rows(METHOD / "hcc26_mandatory_edits.csv")
    ]
    write_csv(
        SEEDS / "high_needs__hcc_edit.csv",
        ["model", "icd10_code", "min_age", "max_age", "sex", "cc"],
        edits,
    )

    factors: list[list[object]] = []
    for row in rows(METHOD / "hcc26_cms_hcc_v28_relative_factors.csv"):
        variable = row["variable"]
        for segment in V28_SEGMENTS:
            if blank(row[segment]):
                factors.append(["v28", variable, segment, float(row[segment]), payment_hcc(variable), lt65_hcc(variable)])
    for row in rows(METHOD / "hcc26_cmmi_concurrent_v1_relative_factors.csv"):
        variable = row["variable"]
        factors.append(["v1", variable, "all", float(row["relative_factor"]), payment_hcc(variable), lt65_hcc(variable)])
    for row in rows(METHOD / "esrd23_dialysis_relative_factors.csv"):
        variable = row["variable"]
        factors.append(["esrd", variable, "all", float(row["relative_factor"]), payment_hcc(variable), ""])
    write_csv(
        SEEDS / "high_needs__factor.csv",
        ["model", "variable", "segment", "relative_factor", "payment_hcc", "lt65_hcc"],
        factors,
    )

    hcpcs = [
        [int(row["list_year"]), blank(row["hcpcs_code"]).upper()]
        for row in rows(METHOD / "raf26_eligible_cpt_hcpcs.csv")
    ]
    write_csv(SEEDS / "high_needs__eligible_hcpcs.csv", ["list_year", "hcpcs_code"], hcpcs)

    kim_dx: list[list[object]] = []
    for version, path in ((10, KIM / "CFI_ICD10CM_V2020.tab"), (9, KIM / "CFI_ICD9CM_V32.tab")):
        for row in rows(path):
            kim_dx.append([version, blank(row["dx"]).upper().replace(".", ""), int(row["disease_number"])])
    write_csv(SEEDS / "high_needs__kim_dx.csv", ["icd_version", "dx", "disease_number"], kim_dx)

    px_lines = []
    for line in (KIM / "pxlookup.txt").read_text().splitlines():
        line = line.split("#", 1)[0].strip()
        if line:
            px_lines.append(line)
    px_rows = list(csv.DictReader(px_lines, delimiter="\t"))
    write_csv(
        SEEDS / "high_needs__kim_px.csv",
        ["range_start", "range_stop", "disease_number"],
        [[row["start"].upper(), row["stop"].upper(), int(row["disease_number"])] for row in px_rows],
    )
    weights = list(csv.DictReader((KIM / "disease_weight.txt").read_text().splitlines(), delimiter="\t"))
    write_csv(
        SEEDS / "high_needs__kim_weight.csv",
        ["disease_number", "weight"],
        [[int(row["disease_number"]), float(row["weight"])] for row in weights],
    )

    steps = {
        "v28": hierarchy_steps(METHOD / "hcc26_cms_hcc_v28_hierarchies.csv", sort_parents=False),
        "v1": hierarchy_steps(METHOD / "hcc26_cmmi_concurrent_v1_hierarchies.csv", sort_parents=False),
        "esrd": hierarchy_steps(METHOD / "esrd23_hierarchies.csv", sort_parents=True),
    }
    body = [
        "{# Generated by scripts/build_risk_seeds.py. Hierarchy order is the published order. #}",
        "{% macro high_needs_hierarchy_ctes(model_name) %}",
        "{%- set steps = {",
    ]
    for name, items in steps.items():
        rendered = ", ".join(
            "{" + f"'parent': {parent}, 'drop': [{', '.join(str(value) for value in dropped)}]" + "}"
            for parent, dropped in items
        )
        body.append(f"  '{name}': [{rendered}],")
    body.append("} %}")
    body.append("{%- for step in steps[model_name] %}")
    body.append(", step_{{ loop.index }} as (")
    body.append("    select source.person_id, source.data_source, source.check_date, source.hcc")
    body.append("    from step_{{ loop.index0 }} as source")
    body.append("    where not (")
    body.append("        source.hcc in ({{ step['drop'] | join(', ') }})")
    body.append("        and exists (")
    body.append("            select 1")
    body.append("            from step_{{ loop.index0 }} as parent")
    body.append("            where parent.person_id = source.person_id")
    body.append("                and parent.data_source = source.data_source")
    body.append("                and parent.check_date = source.check_date")
    body.append("                and parent.hcc = {{ step['parent'] }}")
    body.append("        )")
    body.append("    )")
    body.append(")")
    body.append("{%- endfor %}")
    body.append(", hierarchical as (")
    body.append("    select * from step_{{ steps[model_name] | length }}")
    body.append(")")
    body.append("{% endmacro %}")
    (ROOT / "macros" / "high_needs__generated_hierarchies.sql").write_text("\n".join(body) + "\n")
    print(f"icd {len(icd)} mce {len(mce)} edits {len(edits)} factors {len(factors)} hcpcs {len(hcpcs)} kim_dx {len(kim_dx)}")
    print({name: len(items) for name, items in steps.items()})


if __name__ == "__main__":
    main()
