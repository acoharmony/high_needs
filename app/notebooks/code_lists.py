import marimo

__generated_with = "0.26.0"
app = marimo.App(width="medium", app_title="High Needs code lists")


@app.cell
def _():
    import sys
    from pathlib import Path

    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

    import marimo as mo

    from charts import category_bar
    from data import filter_codes, load_code_list, package_version, resolve_database

    return category_bar, filter_codes, load_code_list, mo, package_version, resolve_database  # pragma: no cover


@app.cell
def _(load_code_list, mo, package_version, resolve_database):
    database = resolve_database()
    mobility = load_code_list("mobility", database)
    frailty = load_code_list("frailty", database)
    mo.md(
        f"""
        # High Needs code lists

        Package `high_needs` {package_version()}. Appendix B Table B.1 and
        Table B.2 from `{database}`.

        Mobility diagnoses: **{len(mobility)}**. Frailty equipment codes: **{len(frailty)}**.
        """
    )
    return frailty, mobility  # pragma: no cover


@app.cell
def _(mo):
    which = mo.ui.radio(
        options=["Mobility diagnoses", "Frailty equipment"],
        value="Mobility diagnoses",
        inline=True,
    )
    query = mo.ui.text(label="Code or category", placeholder="G35 or hospital bed")
    mo.hstack([which, query], justify="start", gap=2)
    return query, which  # pragma: no cover


@app.cell
def _(category_bar, filter_codes, frailty, mo, mobility, query, which):
    selected = mobility if which.value == "Mobility diagnoses" else frailty
    matched = filter_codes(selected, query.value)
    mo.vstack(
        [
            mo.md(f"**{len(matched)}** of **{len(selected)}** codes"),
            category_bar(
                matched,
                "Mobility categories" if which.value == "Mobility diagnoses" else "Equipment categories",
            ),
            matched,
        ]
    )
    return (matched,)  # pragma: no cover


if __name__ == "__main__":  # pragma: no cover
    app.run()
