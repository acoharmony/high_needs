#!/bin/bash
# One process group: the mart, Streamlit, and both notebooks come from this image.
set -euo pipefail

if [[ -n "${HIGH_NEEDS_DUCKDB:-}" ]]; then
  if [[ ! -f "${HIGH_NEEDS_DUCKDB}" ]]; then
    echo "HIGH_NEEDS_DUCKDB does not exist: ${HIGH_NEEDS_DUCKDB}" >&2
    exit 1
  fi
else
  export HIGH_NEEDS_DUCKDB=/opt/high_needs/demo.duckdb
fi

cd /opt/high_needs/app

marimo run notebooks/identification.py --host 0.0.0.0 --port 2718 --no-token --headless &
identification_pid=$!
marimo run notebooks/code_lists.py --host 0.0.0.0 --port 2719 --no-token --headless &
codes_pid=$!
streamlit run streamlit_app.py --server.address 0.0.0.0 --server.port 8501 --server.headless true &
streamlit_pid=$!

shutdown() {
  kill "${identification_pid}" "${codes_pid}" "${streamlit_pid}" 2>/dev/null || true
}
trap shutdown EXIT INT TERM

wait -n "${identification_pid}" "${codes_pid}" "${streamlit_pid}"
exit $?
