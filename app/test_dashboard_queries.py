"""Run the package test suite.

The image build calls this after dbt build. Coverage is configured in
pyproject.toml and fails under 100% branch coverage of the review apps.
"""

from __future__ import annotations

import sys
from pathlib import Path


def main() -> int:
    import pytest

    root = Path(__file__).resolve().parents[1]
    return pytest.main(["--rootdir", str(root), str(root / "app" / "tests")])


if __name__ == "__main__":  # pragma: no cover
    sys.exit(main())
