"""Plotly charts shared by the Streamlit app and the Marimo notebook."""

from __future__ import annotations

import pandas as pd
import plotly.graph_objects as go

INK = "#1B2421"
TEAL = "#0F6E6E"
CLAY = "#C4622D"
MIST = "#B7C9C4"
GRID = "#E4E0D6"


def _layout(fig: go.Figure, height: int, legend: bool = False) -> go.Figure:
    fig.update_layout(
        paper_bgcolor="rgba(0,0,0,0)",
        plot_bgcolor="rgba(0,0,0,0)",
        margin=dict(l=8, r=8, t=36, b=8),
        height=height,
        font=dict(color=INK, size=13),
        showlegend=legend,
        legend=dict(orientation="h", y=1.14, x=0),
    )
    return fig


def criterion_bar(counts: pd.DataFrame, title: str) -> go.Figure:
    ordered = counts.iloc[::-1]
    fig = go.Figure(
        go.Bar(
            x=ordered["beneficiaries"],
            y=ordered["criterion"],
            orientation="h",
            marker_color=TEAL,
            text=ordered["beneficiaries"],
            textposition="outside",
            cliponaxis=False,
        )
    )
    fig.update_xaxes(title="Beneficiaries", gridcolor=GRID, rangemode="tozero")
    fig.update_yaxes(title="")
    fig.update_layout(title=title)
    return _layout(fig, 380)


def checks_bar(by_date: pd.DataFrame) -> go.Figure:
    fig = go.Figure()
    if by_date.empty:
        fig.update_layout(title="No checks in this filter")
        return _layout(fig, 280)
    labels = [str(value) for value in by_date["check_date"]]
    fig.add_bar(name="Observed", x=labels, y=by_date["observed"], marker_color=MIST)
    fig.add_bar(
        name="Met a criterion",
        x=labels,
        y=by_date["met"],
        marker_color=CLAY,
    )
    fig.update_layout(barmode="group", title="Checks")
    fig.update_yaxes(gridcolor=GRID, rangemode="tozero", title="Beneficiaries")
    fig.update_xaxes(title="Check date")
    return _layout(fig, 340, legend=True)


def category_bar(frame: pd.DataFrame, title: str) -> go.Figure:
    counts = (
        frame.groupby("category", as_index=False)
        .size()
        .rename(columns={"size": "codes"})
        .sort_values(["codes", "category"])
    )
    fig = go.Figure(
        go.Bar(
            x=counts["codes"],
            y=counts["category"],
            orientation="h",
            marker_color=TEAL,
        )
    )
    fig.update_xaxes(title="Codes", gridcolor=GRID, rangemode="tozero")
    fig.update_layout(title=title)
    return _layout(fig, max(280, 28 * len(counts) + 80))
