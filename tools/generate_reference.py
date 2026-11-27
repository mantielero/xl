#!/usr/bin/env python3
"""Generate precomputed differential-read reference data for tests/fixtures.

Calamine is invoked through `tools/reference_calamine`; openpyxl is imported by
this script and must be installed in the active Python environment. The output
is deterministic: no timestamps and sorted JSON keys.
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import math
import subprocess
import sys
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "tests" / "fixtures" / "manifest.tsv"


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def load_manifest() -> list[dict[str, str]]:
    fixtures: list[dict[str, str]] = []
    for line in MANIFEST.read_text(encoding="utf-8").splitlines():
        if not line.strip() or line.startswith("#"):
            continue
        fields = line.split("\t")
        if len(fields) != 6:
            raise SystemExit(f"malformed manifest line: {line!r}")
        path, source, upstream, upstream_sha, committed_sha, cases = fields
        fixtures.append(
            {
                "path": path,
                "source": source,
                "upstream": upstream,
                "upstreamSha256": upstream_sha,
                "sha256": committed_sha,
                "cases": cases,
            }
        )
    return fixtures


def calamine_dump(binary: Path, path: Path) -> dict[str, Any]:
    completed = subprocess.run(
        [str(binary), str(path)],
        cwd=ROOT,
        check=True,
        capture_output=True,
        text=True,
    )
    return json.loads(completed.stdout)


def datetime_text(value: dt.date | dt.time) -> str:
    if isinstance(value, dt.time):
        text = value.strftime("%H:%M:%S")
        milliseconds = value.microsecond // 1000
        return f"{text}.{milliseconds:03d}" if milliseconds else text
    text = value.strftime("%Y-%m-%dT%H:%M:%S")
    milliseconds = getattr(value, "microsecond", 0) // 1000
    return f"{text}.{milliseconds:03d}" if milliseconds else text


def normalize_openpyxl(value: Any) -> dict[str, Any]:
    if isinstance(value, bool):
        return {"kind": "boolean", "text": "TRUE" if value else "FALSE"}
    if isinstance(value, int):
        return {"kind": "number", "text": str(value), "number": float(value)}
    if isinstance(value, float):
        return {"kind": "number", "text": str(value), "number": value}
    if isinstance(value, str):
        if value in {"#DIV/0!", "#NAME?", "#VALUE!", "#NULL!", "#REF!", "#NUM!", "#N/A"}:
            return {"kind": "error", "text": value}
        return {"kind": "string", "text": value}
    if isinstance(value, dt.datetime):
        return {"kind": "date", "text": datetime_text(value)}
    if isinstance(value, dt.date):
        return {
            "kind": "date",
            "text": datetime_text(dt.datetime(value.year, value.month, value.day)),
        }
    if isinstance(value, dt.time):
        return {"kind": "time", "text": datetime_text(value)}
    if isinstance(value, dt.timedelta):
        return {"kind": "durationIso", "text": value.__str__()}
    raise SystemExit(f"unsupported openpyxl cell value: {value!r}")


def openpyxl_dump(path: Path) -> dict[str, Any]:
    import openpyxl

    workbook = openpyxl.load_workbook(path, data_only=True, read_only=False)
    sheets: list[dict[str, Any]] = []
    for sheet in workbook.worksheets:
        cells: dict[str, Any] = {}
        for row in sheet.iter_rows():
            for cell in row:
                if cell.value is None:
                    continue
                value = normalize_openpyxl(cell.value)
                if value["kind"] != "empty":
                    cells[cell.coordinate] = value
        sheets.append({"name": sheet.title, "cells": cells})
    return {"tool": {"name": "openpyxl", "version": openpyxl.__version__}, "sheets": sheets}


def equivalent(left: dict[str, Any], right: dict[str, Any]) -> bool:
    if left["kind"] == "number" and right["kind"] == "number":
        return math.isclose(
            float(left["number"]),
            float(right["number"]),
            rel_tol=1e-12,
            abs_tol=1e-12,
        )
    if left["kind"] != right["kind"]:
        return False
    return left.get("text", "") == right.get("text", "")


def expected_sheets(
    calamine: dict[str, Any],
    openpyxl_data: dict[str, Any],
    fixture_path: str,
    disagreements: list[dict[str, Any]],
) -> list[dict[str, Any]]:
    by_name = {sheet["name"]: sheet for sheet in openpyxl_data.get("sheets", [])}
    result: list[dict[str, Any]] = []

    for calamine_sheet in calamine.get("sheets", []):
        name = calamine_sheet["name"]
        openpyxl_sheet = by_name.pop(name, None)
        if openpyxl_sheet is None:
            disagreements.append(
                {
                    "path": fixture_path,
                    "sheet": name,
                    "cell": "*",
                    "calamine": "sheet available",
                    "openpyxl": "sheet missing",
                }
            )
            result.append({"name": name, "cells": calamine_sheet.get("cells", {})})
            continue

        expected_cells: dict[str, Any] = {}

        for cell, calamine_value in calamine_sheet.get("cells", {}).items():
            openpyxl_value = openpyxl_sheet.get("cells", {}).get(cell)
            if openpyxl_value is not None and equivalent(calamine_value, openpyxl_value):
                expected_cells[cell] = calamine_value
                continue
            disagreements.append(
                {
                    "path": fixture_path,
                    "sheet": name,
                    "cell": cell,
                    "calamine": calamine_value,
                    "openpyxl": openpyxl_value,
                }
            )
            expected_cells[cell] = calamine_value

        for cell, openpyxl_value in openpyxl_sheet.get("cells", {}).items():
            if cell in expected_cells:
                continue
            disagreements.append(
                {
                    "path": fixture_path,
                    "sheet": name,
                    "cell": cell,
                    "calamine": None,
                    "openpyxl": openpyxl_value,
                }
            )
            expected_cells[cell] = openpyxl_value

        result.append({"name": name, "cells": expected_cells})

    for name, openpyxl_sheet in by_name.items():
        disagreements.append(
            {
                "path": fixture_path,
                "sheet": name,
                "cell": "*",
                "calamine": None,
                "openpyxl": openpyxl_sheet.get("cells", {}),
            }
        )

    return result


def load_expectations(path: Path | None) -> set[tuple[str, str, str]]:
    if path is None or not path.exists():
        return set()
    data = json.loads(path.read_text(encoding="utf-8"))
    return {
        (item["path"], item["sheet"], item["cell"])
        for item in data.get("sourceDisagreements", [])
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--calamine-bin",
        type=Path,
        default=ROOT / "tools" / "reference_calamine" / "target" / "debug" / "xl-reference-calamine",
        help="path to the compiled calamine dumper",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=ROOT / "tests" / "fixtures" / "reference.json",
        help="output JSON file",
    )
    parser.add_argument(
        "--expectations",
        type=Path,
        default=ROOT / "tests" / "fixtures" / "differential_expectations.json",
        help="curated source disagreements and known gaps",
    )
    args = parser.parse_args()

    if not args.calamine_bin.is_file():
        raise SystemExit(
            f"calamine dumper not found: {args.calamine_bin}\n"
            f"build it with: cargo build --manifest-path "
            f"{ROOT / 'tools' / 'reference_calamine' / 'Cargo.toml'}"
        )

    known_disagreements = load_expectations(args.expectations)
    fixtures = []
    disagreements: list[dict[str, Any]] = []

    for fixture in load_manifest():
        path = ROOT / fixture["path"]
        actual_sha = sha256(path)
        if actual_sha != fixture["sha256"]:
            raise SystemExit(
                f"fixture checksum mismatch: {fixture['path']} "
                f"(expected {fixture['sha256']}, got {actual_sha})"
            )

        calamine = calamine_dump(args.calamine_bin, path)
        openpyxl_data = openpyxl_dump(path)
        sheets = expected_sheets(calamine, openpyxl_data, fixture["path"], disagreements)

        fixtures.append(
            {
                **fixture,
                "sources": {"calamine": calamine, "openpyxl": openpyxl_data},
                "expected": {"sheets": sheets},
            }
        )
        print(f"reference: {fixture['path']}", file=sys.stderr)

    reference = {
        "schemaVersion": 1,
        "toolVersions": {
            "calamine": "0.38.0",
            "openpyxl": openpyxl_data["tool"]["version"],
        },
        "normalization": {
            "numbers": "IEEE-754 double with relative tolerance 1e-12",
            "booleans": "TRUE/FALSE",
            "dates": "ISO-8601 text from calamine; serial number kept for xl",
            "emptyCells": "omitted",
            "canonicalSource": "calamine; openpyxl is checked for agreement",
        },
        "sourceDisagreements": disagreements,
        "fixtures": fixtures,
    }

    args.output.write_text(
        json.dumps(reference, indent=2, ensure_ascii=False, sort_keys=True, allow_nan=False)
        + "\n",
        encoding="utf-8",
    )
    print(f"wrote {args.output.relative_to(ROOT)}", file=sys.stderr)

    actual_disagreements = {
        (item["path"], item["sheet"], item["cell"]) for item in disagreements
    }
    if actual_disagreements != known_disagreements:
        unexpected = sorted(actual_disagreements - known_disagreements)
        stale = sorted(known_disagreements - actual_disagreements)
        raise SystemExit(
            "source disagreements differ from curated expectations\n"
            f"unexpected: {unexpected}\nstale: {stale}\n"
            f"details are in {args.output}"
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
