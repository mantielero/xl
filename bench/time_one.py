#!/usr/bin/env python3
"""Run one benchmark command and report wall time and peak child RSS as JSON."""

from __future__ import annotations

import argparse
import json
import resource
import subprocess
import time


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--timeout", type=float, default=3600.0)
    parser.add_argument("command", nargs="+")
    args = parser.parse_args()

    start = time.perf_counter()
    try:
        completed = subprocess.run(
            args.command,
            capture_output=True,
            text=True,
            timeout=args.timeout,
        )
        result = {
            "returncode": completed.returncode,
            "stdout": completed.stdout,
            "stderr": completed.stderr,
        }
    except subprocess.TimeoutExpired as error:
        result = {
            "returncode": 124,
            "stdout": error.stdout or "",
            "stderr": (error.stderr or "") + "\nTIMEOUT",
        }

    elapsed = time.perf_counter() - start
    max_rss_kb = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
    result.update({"wall_seconds": elapsed, "max_rss_kb": max_rss_kb})
    print(json.dumps(result, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
