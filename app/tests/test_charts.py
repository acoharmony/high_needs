"""Chart builders return a figure for empty and populated inputs."""

from __future__ import annotations

from datetime import date

import pandas as pd

from charts import category_bar, checks_bar, criterion_bar


def test_charts() -> None:
    counts = pd.DataFrame(
        {
            "criterion": ["Mobility impairment", "SNF 45 days"],
            "beneficiaries": [2, 0],
        }
    )
    bar = criterion_bar(counts, "Sticky criteria")
    assert bar.layout.title.text == "Sticky criteria"
    assert list(bar.data[0].x) == [0, 2]

    by_date = pd.DataFrame(
        {
            "check_date": [date(2027, 1, 1)],
            "observed": [13],
            "met": [4],
        }
    )
    grouped = checks_bar(by_date)
    assert grouped.layout.showlegend is True
    assert grouped.data[0].name == "Observed"
    assert grouped.data[1].name == "Met a criterion"

    empty = checks_bar(by_date.iloc[0:0])
    assert empty.layout.title.text == "No checks in this filter"
    assert empty.data == ()

    codes = pd.DataFrame(
        {
            "category": ["Hospital Beds", "Hospital Beds", "Transfer Equipment"],
            "hcpcs_code": ["E0250", "E0260", "E1035"],
        }
    )
    categories = category_bar(codes, "Equipment categories")
    assert categories.layout.title.text == "Equipment categories"
    assert list(categories.data[0].y) == ["Transfer Equipment", "Hospital Beds"]
    assert list(categories.data[0].x) == [1, 2]
