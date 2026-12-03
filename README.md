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
| 3. Kim frailty index | Kim claims-based frailty index of 0.35 or greater on the check's 12-month window. |
| 4. A&D risk | Aged-and-disabled score of 3.0 or greater, and the person is not ESRD at the check. |
| 5. ESRD risk | ESRD dialysis score of 0.35 or greater, and the person is ESRD at the check. |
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

Criteria 3, 4, 5, and 6 use scores this package calculates from Tuva
`medical_claim` and `eligibility` for each observed check. Age is the age at
the check date. The person is scored as a community continuing enrollee. The
score kept for a criterion is the raw sum of relative factors for that model's
published coefficients. A missing age or sex leaves the score row out, the
criterion unmet, and `risk_score_status` equal to `not_supplied`.

| Score | Calculation on the check's 12-month diagnoses |
| --- | --- |
| Aged-and-disabled | The greater of the 2024 CMS-HCC V28 community continuing-enrollee raw sum and the CMMI HCC Concurrent Model V1 raw sum. V1 is the ACO REACH model built on V24 HCCs, with HCC 134 excluded. |
| ESRD | The 2023 CMS-HCC ESRD dialysis model (Payment Year 2023 V24), raw sum. Criteria 5 and 6 read it when the person is ESRD at the check. |
| Kim frailty index | The official claims-based frailty index. Distinct diseases in the 12-month window, intercept 0.10288, rounded to 6 places. A diagnosis on or after 2015-10-01 matches the ICD-10 table. An earlier diagnosis matches the ICD-9 table. A procedure matches when the code has length 5, its fifth character is not a letter, and it falls in a published range. |

V28 and the ESRD model keep a diagnosis from an inpatient bill type `11` or
`41` with no procedure screen. An outpatient bill type `12`, `13`, `43`, `71`,
`73`, `76`, `77`, or `85`, and a professional claim with no bill type, keep
their diagnoses when one line on the claim has a CPT/HCPCS code on the list
for that service year (or the earliest list, when the service year is earlier
than every published list). Frequency digit `8` drops the claim. Tuva
`medical_claim` carries `hcpcs_code` and no CMS specialty, so the concurrent
model uses this same CPT/HCPCS filter. The Kim index reads every claim in the
12-month window.

V28 uses the community segment for full-benefit dual (`02`, `04`, `08`),
partial-benefit dual (`01`, `03`, `05`, `06`), or non-dual, and aged when the
age is 65 or over. The ESRD model adds the full-benefit or partial-benefit
interaction, the originally disabled term, and the originally ESRD term when
those enrollment fields say so. Long-term institutional status is not on the
Tuva claim, and the four post-graft indicators stay off.

To replace the calculation with scores you already have, point the package at
that model from the root project. The model has one row per person, data
source, and check date, with `ad_risk_score`, `esrd_risk_score`, and
`kim_frailty_score`.

```yaml
vars:
  high_needs_risk_scores_override: "{{ ref('my_high_needs_risk_scores') }}"
```

## Install

Release `v0.1.1`. In the root project that already installs Tuva Core from the
CCLF connector:

```yaml
packages:
  - git: "https://github.com/acoharmony/high_needs.git"
    revision: v0.1.1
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
docker pull ghcr.io/acoharmony/high-needs:0.1.1
docker run --rm \
  -p 127.0.0.1:8501:8501 \
  -p 127.0.0.1:2718:2718 \
  -p 127.0.0.1:2719:2719 \
  ghcr.io/acoharmony/high-needs:0.1.1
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
  ghcr.io/acoharmony/high-needs:0.1.1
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
bill-type and admit-type normalizations. The default build passes a fixture
score override so those identification checks stay on the supplied scores.
`assert_calculated_risk_scores` reads the calculated V28, concurrent, ESRD,
and Kim scores directly. `uv run pytest` checks that the Streamlit app and
the notebooks read the mart. It rebuilds the mart on the calculated scores,
with the sample-score var set either way, and with an April alignment. Pytest
fails below 100% branch coverage of the review apps.

```bash
uv sync --group dev
cd integration_tests
uv run dbt deps --profiles-dir profiles
uv run dbt build --profiles-dir profiles
cd ..
uv run pytest
```
