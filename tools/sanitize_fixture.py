#!/usr/bin/env python3
"""Copy an XLSX fixture with generic document properties.

The upstream test files often contain real contributor names in
`docProps/core.xml` and company names in `docProps/app.xml`.  This script
rewrites only those fields, keeps every other package part unchanged and uses
a fixed ZIP timestamp so that the result is reproducible.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path
from zipfile import ZipInfo, ZipFile

FIXED_ZIP_DATE = (1980, 1, 1, 0, 0, 0)
REPLACEMENTS = {
    "creator": "xl-fixture",
    "lastModifiedBy": "xl-fixture",
    "Company": "None",
    "Manager": "None",
}
PROPERTY_PARTS = {"docProps/core.xml", "docProps/app.xml"}


def replace_element(text: str, local_name: str, value: str) -> str:
    pattern = re.compile(
        r"(<(?:\w+:)?"
        + re.escape(local_name)
        + r"\b[^>]*>)(.*?)(</(?:\w+:)?"
        + re.escape(local_name)
        + r"\s*>)",
        re.DOTALL,
    )
    return pattern.sub(lambda match: match.group(1) + value + match.group(3), text)


def sanitize(source: Path, destination: Path) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(source, "r") as original:
        with ZipFile(destination, "w") as sanitized:
            for info in original.infolist():
                data = original.read(info.filename)
                if info.filename in PROPERTY_PARTS:
                    text = data.decode("utf-8")
                    for local_name, value in REPLACEMENTS.items():
                        text = replace_element(text, local_name, value)
                    data = text.encode("utf-8")

                output_info = ZipInfo(info.filename, date_time=FIXED_ZIP_DATE)
                output_info.comment = info.comment
                output_info.compress_type = info.compress_type
                output_info.create_system = info.create_system
                output_info.external_attr = info.external_attr
                output_info.extra = info.extra
                output_info.internal_attr = info.internal_attr
                sanitized.writestr(output_info, data)

    with ZipFile(destination, "r") as result:
        for part in sorted(PROPERTY_PARTS):
            if part not in result.namelist():
                continue
            text = result.read(part).decode("utf-8")
            for local_name, value in REPLACEMENTS.items():
                pattern = re.compile(
                    r"<(?:\w+:)?"
                    + re.escape(local_name)
                    + r"\b[^>]*>(.*?)</(?:\w+:)?"
                    + re.escape(local_name)
                    + r"\s*>",
                    re.DOTALL,
                )
                for match in pattern.finditer(text):
                    if match.group(1) != value:
                        raise ValueError(
                            f"{destination}:{part}: {local_name} was not sanitized"
                        )


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit("usage: sanitize_fixture.py SOURCE.xlsx DESTINATION.xlsx")
    sanitize(Path(sys.argv[1]), Path(sys.argv[2]))


if __name__ == "__main__":
    main()
