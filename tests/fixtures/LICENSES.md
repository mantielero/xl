# Fixture corpus licenses and provenance (Phase 0, task 0.2)

This directory contains a curated corpus of real `.xlsx` files taken from the
public test suites of the projects named below. Every source repository was
checked for a license file at the exact pinned revision. The license texts are
copied verbatim into [`licenses/`](licenses/) so that the corpus can be
redistributed with the required notices.

No fixture is committed directly from an unpinned branch. The exact upstream
bytes, the sanitized bytes and the source path are recorded in
[`manifest.tsv`](manifest.tsv). [`SHA256SUMS`](SHA256SUMS) covers every file in
this directory. `tools/download_fixtures.sh` reproduces the corpus and verifies
both sets of checksums.

## Source licenses

| Source | Pinned revision | License | License text | Redistribution note |
| --- | --- | --- | --- | --- |
| [tafia/calamine](https://github.com/tafia/calamine) | `93e2e6b32b87a7b1e80bd036ea63bbe6f1ca90a6` | MIT, Copyright (c) 2016 Johann Tuffe | [`calamine-LICENSE-MIT.md`](licenses/calamine-LICENSE-MIT.md) | MIT notice retained. |
| [jmcnamara/rust_xlsxwriter](https://github.com/jmcnamara/rust_xlsxwriter) | `e6dec73066a38d0a7ff8d12684ed0812156d639f` | Dual MIT / Apache-2.0, Copyright 2022-2026 John McNamara | [`rust_xlsxwriter-LICENSE_Apache2.0`](licenses/rust_xlsxwriter-LICENSE_Apache2.0), [`rust_xlsxwriter-LICENSE_MIT`](licenses/rust_xlsxwriter-LICENSE_MIT) | Redistributed under Apache-2.0; both texts included. |
| [apache/poi](https://github.com/apache/poi) | `f63b77bb7497d950073969f9d418f2270dd87edd` | Apache-2.0, Copyright 2003-2026 The Apache Software Foundation | [`apache-poi-LICENSE`](licenses/apache-poi-LICENSE), [`apache-poi-NOTICE`](licenses/apache-poi-NOTICE) | Apache license and NOTICE retained. |
| [ClosedXML/ClosedXML](https://github.com/ClosedXML/ClosedXML) | `057f5976c788d97e8eac86d1a528bd5411d9386e` | MIT, Copyright (c) 2016 ClosedXML | [`closedxml-LICENSE`](licenses/closedxml-LICENSE) | MIT notice retained. |
| [openpyxl](https://foss.heptapod.net/openpyxl/openpyxl) | `52c77fdee169dceefc11aceef956aa0367e9759a` | MIT, Copyright (c) 2010 openpyxl | [`openpyxl-LICENCE.rst`](licenses/openpyxl-LICENCE.rst) | Official Heptapod repository; GitHub mirrors returned HTTP 404. |
| [jmcnamara/libxlsxwriter](https://github.com/jmcnamara/libxlsxwriter) | `282500e0b792d2f8d26d21e75c077ee9a102db60` | FreeBSD-style, Copyright 2014-2026 John McNamara | [`libxlsxwriter-License.txt`](licenses/libxlsxwriter-License.txt) | GitHub API reports `NOASSERTION`; the repository license file was inspected directly. |

## Fixture inventory

| Fixture | Source | License | Cases covered |
| --- | --- | --- | --- |
| `tests/fixtures/calamine/date.xlsx` | calamine | MIT | dates, 1900-date-system |
| `tests/fixtures/calamine/date_1904.xlsx` | calamine | MIT | 1904-date-system, dates |
| `tests/fixtures/calamine/empty_sheet.xlsx` | calamine | MIT | empty-sheet, drawing |
| `tests/fixtures/calamine/errors.xlsx` | calamine | MIT | error-cells, cached-errors |
| `tests/fixtures/calamine/rich_text_shared_strings.xlsx` | calamine | MIT | rich-text, shared-strings |
| `tests/fixtures/calamine/richtext-namespaced.xlsx` | calamine | MIT | namespace-prefixes, BOM, line-breaks |
| `tests/fixtures/calamine/shared_formula_simple.xlsx` | calamine | MIT | shared-formulas |
| `tests/fixtures/calamine/strict_iso_paths.xlsx` | calamine | MIT | strict-ooxml, unusual-part-names |
| `tests/fixtures/rust_xlsxwriter/array_formula01.xlsx` | rust_xlsxwriter | Apache-2.0 (dual MIT/Apache-2.0) | array-formula |
| `tests/fixtures/rust_xlsxwriter/table01.xlsx` | rust_xlsxwriter | Apache-2.0 (dual MIT/Apache-2.0) | tables |
| `tests/fixtures/apache_poi/SampleSS.strict.xlsx` | apache_poi | Apache-2.0 | strict-ooxml, shared-strings, formulas |
| `tests/fixtures/apache_poi/SimpleStrict.xlsx` | apache_poi | Apache-2.0 | strict-ooxml, dates, ISO-dates |
| `tests/fixtures/apache_poi/TwoSheetsOneHidden.xlsx` | apache_poi | Apache-2.0 | hidden-sheet |
| `tests/fixtures/apache_poi/shared_formulas.xlsx` | apache_poi | Apache-2.0 | shared-formulas, cached-values |
| `tests/fixtures/closedxml/BlankCells.xlsx` | closedxml | MIT | empty-cells, mixed-cells |
| `tests/fixtures/closedxml/HideUnhide.xlsx` | closedxml | MIT | hidden-rows, hidden-columns, namespace-prefixes |
| `tests/fixtures/closedxml/inlined_richtext.xlsx` | closedxml | MIT | inline-rich-text, mixed-cells |
| `tests/fixtures/openpyxl/comments.xlsx` | openpyxl | MIT | legacy-comments, VML |
| `tests/fixtures/openpyxl/conditional_formatting.xlsx` | openpyxl | MIT | conditional-formatting, formulas |
| `tests/fixtures/openpyxl/empty_with_no_properties.xlsx` | openpyxl | MIT | empty-cells, missing-properties |
| `tests/fixtures/openpyxl/hidden_sheets.xlsx` | openpyxl | MIT | hidden-sheet, very-hidden-sheet |
| `tests/fixtures/openpyxl/sample.xlsx` | openpyxl | MIT | mixed-cells, shared-formulas, charts, hyperlinks |
| `tests/fixtures/libxlsxwriter/data_validation01.xlsx` | libxlsxwriter | FreeBSD-style | data-validation, formulas |
| `tests/fixtures/libxlsxwriter/image04.xlsx` | libxlsxwriter | FreeBSD-style | images, drawing, BMP |
| `tests/fixtures/libxlsxwriter/types02.xlsx` | libxlsxwriter | FreeBSD-style | boolean-cells, mixed-cells |

## Privacy and deterministic rewriting

The upstream test files frequently contain contributor names in
`docProps/core.xml` and company names in `docProps/app.xml`. To avoid shipping
personal data, every fixture is passed through
[`tools/sanitize_fixture.py`](../../tools/sanitize_fixture.py):

- `creator` and `lastModifiedBy` become `xl-fixture`;
- `Company` and `Manager` become `None`;
- all other package parts are copied byte for byte;
- ZIP entry timestamps are fixed to 1980-01-01 so that the result is
  reproducible across machines.

The sanitizer verifies its own output before the download script accepts it.
The worksheets, shared strings, styles, relationships, drawings and unknown
parts that the parser must handle are therefore unchanged from upstream.

## Files deliberately excluded

- `ClosedXML.Tests/Resource/TryToLoad/LO/**` and other LibreOffice-sourced
  fixtures from ClosedXML: third-party origin and redistribution terms were not
  established for those individual files.
- Apache POI `clusterfuzz-*` and `poc-*` XLSX files: intentionally malformed
  inputs belong in the fuzz corpus of Phase 1, not in the normative feature
  corpus.
- All `.xls`, `.xlsb`, `.ods` and `.xlsm` files: this corpus targets `.xlsx`
  for Phase 0; other formats can be added when a reader for them is planned.
- Fixtures whose repository-level license could not be confirmed. None were
  selected.

## Reproduction

From the repository root:

```bash
bash tools/download_fixtures.sh
```

The script needs `curl`, `python3` and `sha256sum` (or `shasum -a 256` on
macOS). It downloads each pinned upstream file, verifies its SHA-256, sanitizes
document properties, verifies the committed fixture SHA-256, downloads the
license texts and finally checks `SHA256SUMS`.
