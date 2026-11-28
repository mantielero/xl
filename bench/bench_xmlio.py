#!/usr/bin/env python3
"""Generate XML benchmarks for xl/xmlio and measure each parser in isolation.

Usage:
  bench/bench_xmlio.py generate --sheet /tmp/opencode/sheet_1m.xml --rows 1000000
  bench/bench_xmlio.py run --binary /tmp/opencode/bench_xmlio \
      --sheet /tmp/opencode/sheet_1m.xml --sheets /tmp/opencode/sheets.xml \
      --output bench/xmlio_results.json

Each sample is executed through bench/time_one.py so peak RSS is measured for a
single child process. The fastest sample is kept.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
TIME_ONE = HERE / "time_one.py"
NS_MAIN = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
NS_REL = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"


def generate_sheet(path: Path, rows: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", buffering=1 << 20) as handle:
        handle.write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n')
        handle.write(f'<worksheet xmlns="{NS_MAIN}"><sheetData>\n')
        columns = "ABCDEFGHIJ"
        chunk: list[str] = []
        for row in range(1, rows + 1):
            cells = "".join(
                f'<c r="{column}{row}"><v>{row * 10 + index}</v></c>'
                for index, column in enumerate(columns)
            )
            chunk.append(f'<row r="{row}">{cells}</row>\n')
            if len(chunk) == 1000:
                handle.write("".join(chunk))
                chunk.clear()
        handle.write("".join(chunk))
        handle.write("</sheetData></worksheet>\n")


def generate_sheets(path: Path, count: int) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", buffering=1 << 20) as handle:
        handle.write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n')
        handle.write(f'<sheets xmlns="{NS_MAIN}" xmlns:r="{NS_REL}">\n')
        for index in range(1, count + 1):
            handle.write(
                f'<sheet name="Sheet{index}" sheetId="{index}" '
                f'r:id="rId{index}"/>\n'
            )
        handle.write("</sheets>\n")


def measure(binary: Path, mode: str, path: Path, repeats: int, timeout: float) -> dict:
    samples = []
    for _ in range(repeats):
        command = [
            sys.executable,
            str(TIME_ONE),
            "--timeout",
            str(timeout),
            str(binary),
            mode,
            str(path),
        ]
        completed = subprocess.run(command, capture_output=True, text=True)
        if completed.returncode != 0:
            raise RuntimeError(
                f"time_one.py failed for {mode}: {completed.stderr.strip()}"
            )
        sample = json.loads(completed.stdout)
        if sample["returncode"] != 0:
            raise RuntimeError(
                f"{mode} failed: {sample['stdout'].strip()} {sample['stderr'].strip()}"
            )
        samples.append(
            {
                "wall_seconds": sample["wall_seconds"],
                "max_rss_kb": sample["max_rss_kb"],
                "stdout": sample["stdout"].strip(),
            }
        )
    best = min(samples, key=lambda item: item["wall_seconds"])
    return {
        "mode": mode,
        "file": str(path),
        "repeats": repeats,
        "best": best,
        "samples": samples,
    }


def run(args: argparse.Namespace) -> int:
    results = {
        "binary": str(args.binary),
        "sheet_rows": args.rows,
        "sheet_count": args.sheet_count,
        "measurements": [],
    }
    results["measurements"].append(
        measure(args.binary, "tokenizer", args.sheet, args.repeats, args.timeout)
    )
    results["measurements"].append(
        measure(args.binary, "stdxml", args.sheet, args.repeats, args.timeout)
    )
    results["measurements"].append(
        measure(args.binary, "spandom", args.sheets, args.repeats, args.timeout)
    )
    results["measurements"].append(
        measure(args.binary, "xmldom", args.sheets, args.repeats, args.timeout)
    )
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(results, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(results, indent=2))
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)

    generate = sub.add_parser("generate", help="generate benchmark XML files")
    generate.add_argument("--sheet", type=Path, required=True)
    generate.add_argument("--rows", type=int, default=1_000_000)
    generate.add_argument("--sheets", type=Path, required=True)
    generate.add_argument("--sheet-count", type=int, default=1000)

    runner = sub.add_parser("run", help="measure all parser modes")
    runner.add_argument("--binary", type=Path, required=True)
    runner.add_argument("--sheet", type=Path, required=True)
    runner.add_argument("--rows", type=int, default=1_000_000)
    runner.add_argument("--sheets", type=Path, required=True)
    runner.add_argument("--sheet-count", type=int, default=1000)
    runner.add_argument("--output", type=Path, default=HERE / "xmlio_results.json")
    runner.add_argument("--repeats", type=int, default=3)
    runner.add_argument("--timeout", type=float, default=300.0)

    args = parser.parse_args()
    if args.command == "generate":
        generate_sheet(args.sheet, args.rows)
        generate_sheets(args.sheets, args.sheet_count)
        return 0
    return run(args)


if __name__ == "__main__":
    raise SystemExit(main())
