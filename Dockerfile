# The image copies this package, builds its DuckDB mart, and serves the
# dashboard. Rebuilding the image updates the identification logic and the
# review apps together. uv installs the same lockfile the tests use.
FROM python:3.12-slim-bookworm

LABEL org.opencontainers.image.source=https://github.com/acoharmony/high_needs \
    org.opencontainers.image.version=0.1.1 \
    org.opencontainers.image.description="LEAD High Needs identification on a Tuva Medicare ACO population"

COPY --from=ghcr.io/astral-sh/uv:0.10.0 /uv /uvx /bin/

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PROJECT_ENVIRONMENT=/opt/high_needs/.venv \
    PATH="/opt/high_needs/.venv/bin:$PATH" \
    HIGH_NEEDS_DUCKDB=/opt/high_needs/demo.duckdb

WORKDIR /opt/high_needs

COPY pyproject.toml uv.lock ./
RUN uv sync --frozen --no-install-project --group dev

COPY dbt_project.yml ./
COPY macros ./macros
COPY models ./models
COPY seeds ./seeds
COPY tests ./tests
COPY integration_tests/dbt_project.yml integration_tests/packages.yml integration_tests/
COPY integration_tests/profiles ./integration_tests/profiles
COPY integration_tests/models ./integration_tests/models
COPY integration_tests/tests ./integration_tests/tests
COPY app ./app
COPY docker/entrypoint.sh /opt/high_needs/entrypoint.sh

RUN chmod +x /opt/high_needs/entrypoint.sh \
    && cd /opt/high_needs/integration_tests \
    && dbt deps --profiles-dir profiles \
    && dbt build --profiles-dir profiles \
    && cd /opt/high_needs \
    && pytest \
    && uv sync --frozen --no-install-project --no-dev \
    && rm -rf integration_tests/target integration_tests/dbt_packages \
        integration_tests/logs integration_tests/package-lock.yml \
        /root/.cache \
    && useradd --create-home --uid 1000 app \
    && chown -R app:app /opt/high_needs

USER app

EXPOSE 8501 2718 2719

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8501/_stcore/health', timeout=3)"

ENTRYPOINT ["/opt/high_needs/entrypoint.sh"]
