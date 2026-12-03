# High Needs on Tuva

Identifies LEAD High Needs beneficiaries on a Medicare ACO population that has
already been mapped through Tuva. The package reads Tuva Core `medical_claim`
and `eligibility`. It evaluates the seven criteria in section 2.5 of the LEAD
Alignment and Financial Methodology Paper, on the quarterly checks in Tables
2.5.1 and 2.5.2.

## Forks

These forks are the Medicare ACO substrate. They track `tuva-health` and are
unchanged.

| Fork | Role |
| --- | --- |
| [acoharmony/medicare_cclf_connector](https://github.com/acoharmony/medicare_cclf_connector) | CCLF claims to the Tuva input layer |
| [acoharmony/cms_alr_connector](https://github.com/acoharmony/cms_alr_connector) | ACO assignment list to enrollment |
| [acoharmony/cms_mssp_connector](https://github.com/acoharmony/cms_mssp_connector) | MSSP report marts, including benchmark files |
| [acoharmony/cms_mssp_pipeline](https://github.com/acoharmony/cms_mssp_pipeline) | ACO-MS download (`bin/acoms-cli`) and warehouse load |

Run the pipeline, then the ALR connector, then the CCLF connector, then Tuva
Core, then this package. The MSSP connector is the report mart beside that
chain. It is not an input to High Needs identification.

## What is identified

A person meets High Needs at a check when any one criterion holds.

| Criterion | Rule in this package |
| --- | --- |
| 1. Mobility | One inpatient claim, or two other claims on different dates, with an Appendix B Table B.1 diagnosis. Inpatient is bill-type prefix `11`, which is how the CCLF connector stores CMS claim type 60. Lookback is 12 months. |
| 2. Frailty equipment | One claim with an Appendix B Table B.2 HCPCS code. Lookback is 60 months. |
| 3. Kim frailty index | Supplied `kim_frailty_score` of 0.35 or greater. |
| 4. A&D risk | Supplied `ad_risk_score` of 3.0 or greater, and the person is not ESRD at the check. |
| 5. ESRD risk | Supplied `esrd_risk_score` of 0.35 or greater, and the person is ESRD at the check. |
| 6. Moderate risk plus admissions | A&D score in `[2.0, 3.0)` or ESRD score in `[0.24, 0.35)`, on the model that matches ESRD status, plus two or more unplanned inpatient admissions. An unplanned admission is bill-type prefix `11` whose admit type is present and is not `3`. |
| 7. SNF days | At least 45 distinct Medicare-covered days on bill-type prefix `21`, `22`, or `23`. |

The January check (or the April check when `high_needs_alignment_month` is 4)
is always evaluated. A later quarter is evaluated once the claims feed covers
that check's 12-month lookback. After any check qualifies, `beneficiary.high_needs`
stays true for the performance year and `first_high_needs_check_date` is the
earliest qualifying check.

ESRD at a check is the latest eligibility span that overlaps that check's
12-month lookback. The CCLF connector leaves Tuva's `esrd_status` null. This
package reads `medicare_status_code` `11`, `21`, or `31`, or original reason
for entitlement `2` or `3`.

## Risk scores

Criteria 3, 4, 5, and 6 read one row per person, data source, and check date:

| Column | Meaning |
| --- | --- |
| `person_id` | Tuva person |
| `data_source` | Tuva data source |
| `check_date` | `YYYY-01-01`, `YYYY-04-01`, `YYYY-07-01`, or `YYYY-10-01` |
| `ad_risk_score` | Aged-and-disabled score on that check's 12-month window |
| `esrd_risk_score` | ESRD model score on that window |
| `kim_frailty_score` | Kim claims-based frailty index |

Point the package at that model from the root project:

```yaml
vars:
  high_needs_risk_scores_override: "{{ ref('my_high_needs_risk_scores') }}"
```

A missing score leaves that criterion unmet and sets `risk_score_status` to
`not_supplied`. Claims criteria still evaluate. The score has to be the one
for that check's lookback. A calendar-year CMS-HCC score is a different window.

The Kim index, the CMMI concurrent model, and the ESRD risk model are inputs
here. Tuva `cms_hcc` remains the CMS-HCC V28 engine when you choose to build
the aged-and-disabled score from it on the check window.

## Install

Release `v0.1.0`. In the root project that already installs Tuva Core from the
CCLF connector:

```yaml
packages:
  - git: "https://github.com/acoharmony/high_needs.git"
    revision: v0.1.0
```

```bash
dbt deps
dbt build --select package:high_needs
```

The root project enables Tuva claims (`claims_enabled: true`) so
`core__medical_claim` and `core__eligibility` are in the graph.

```yaml
vars:
  high_needs_performance_year: 2027
  high_needs_alignment_month: 1
```

Public models, in the `high_needs` schema:

| Alias | Grain |
| --- | --- |
| `criteria_by_check` | Person, data source, observed check |
| `beneficiary` | Person and data source, sticky for the performance year |

## Scope

This package is the identification step. The High Needs suspecting model, the
emergence score, and benchmark settlement stay in the LEAD project.

## Dashboard

Streamlit and two Marimo notebooks read the mart this package builds. They run
in one container on DuckDB. The image build runs `dbt build` for this package
and writes `demo.duckdb` into the image, so a rebuild updates the
identification logic and the review apps together.

| Surface | URL |
| --- | --- |
| Streamlit | http://localhost:8501 |
| Identification notebook | http://localhost:2718 |
| Code-list notebook | http://localhost:2719 |

```bash
docker pull ghcr.io/acoharmony/high-needs:0.1.0
docker run --rm \
  -p 127.0.0.1:8501:8501 \
  -p 127.0.0.1:2718:2718 \
  -p 127.0.0.1:2719:2719 \
  ghcr.io/acoharmony/high-needs:0.1.0
```

`ghcr.io/acoharmony/high-needs:latest` tracks this release. The host ports are
bound to `127.0.0.1`.

To review a mart already built by this package in a Tuva project, mount that
DuckDB file. The file needs `beneficiary`, `criteria_by_check`, and the code
list seeds.

```bash
docker run --rm \
  -p 127.0.0.1:8501:8501 \
  -p 127.0.0.1:2718:2718 \
  -p 127.0.0.1:2719:2719 \
  -e HIGH_NEEDS_DUCKDB=/data/high_needs.duckdb \
  -v /absolute/path/high_needs.duckdb:/data/high_needs.duckdb:ro \
  ghcr.io/acoharmony/high-needs:0.1.0
```

From a clone of this repo, the same image can be built locally:

```bash
docker build -t high-needs .
docker run --rm \
  -p 127.0.0.1:8501:8501 \
  -p 127.0.0.1:2718:2718 \
  -p 127.0.0.1:2719:2719 \
  high-needs
```

Locally, build the fixture mart and point the apps at it:

```bash
uv sync --group dev
cd integration_tests
uv run dbt deps --profiles-dir profiles
uv run dbt build --profiles-dir profiles
cd ..
export HIGH_NEEDS_DUCKDB="$PWD/integration_tests/high_needs_integration.duckdb"
uv run streamlit run app/streamlit_app.py
uv run marimo run app/notebooks/identification.py
uv run marimo run app/notebooks/code_lists.py
```

## Tests

`integration_tests` builds the package on a DuckDB fixture of thirteen people
and checks the criteria, the lookback dates, the quarterly observation rule,
and the sticky beneficiary flag. The fixture also covers each ESRD signal
(Medicare status `11`, `21`, and `31`, original reason `2` and `3`) and the
bill-type and admit-type normalizations. `uv run pytest` checks that the
Streamlit app and the notebooks read that mart. It rebuilds the mart from the
seed scores, with those scores withheld, and with an April alignment. Pytest
fails below 100% branch coverage of the review apps.

```bash
uv sync --group dev
cd integration_tests
uv run dbt deps --profiles-dir profiles
uv run dbt build --profiles-dir profiles
cd ..
uv run pytest
```
