# Decisions

All decisions are dated, name the discarded alternative and give the reason.
This file is the authoritative record for choices that are not obvious from
the code.

## 2026-11-27 — openpyxl source for the Phase 0 corpus

- **Decision:** use the official Heptapod repository
  `https://foss.heptapod.net/openpyxl/openpyxl` at changeset
  `52c77fdee169dceefc11aceef956aa0367e9759a` for openpyxl fixtures and license
  text.
- **Discarded alternative:** `https://github.com/theorchard/openpyxl` and
  other GitHub mirrors found by repository search.
- **Reason:** the GitHub URLs return HTTP 404, while the Heptapod project is
  reachable, exposes a revision API and its sdist contains the MIT license.

## 2026-11-27 — sanitize fixture document properties

- **Decision:** rewrite `creator`, `lastModifiedBy`, `Company` and `Manager`
  in every committed fixture through `tools/sanitize_fixture.py`; record both
  upstream and committed SHA-256 values in `tests/fixtures/manifest.tsv`.
- **Discarded alternative:** commit upstream files unchanged.
- **Reason:** several upstream test files contain real contributor names and
  company names. `AGENTS.md` forbids committing personal data. Rewriting only
  these metadata fields keeps the spreadsheet parts under test identical to
  upstream and keeps the corpus deterministic.

## 2026-11-27 — libxlsxwriter fixtures are redistributable

- **Decision:** include three `.xlsx` files from `jmcnamara/libxlsxwriter` and
  commit its `License.txt` verbatim.
- **Discarded alternative:** exclude the whole source because GitHub's license
  API classifies it as `NOASSERTION`.
- **Reason:** the repository's own license file is a FreeBSD-style license that
  permits redistribution of source and binary forms when the copyright notice,
  conditions and disclaimer are retained.

## 2026-11-27 — exclude LibreOffice-sourced ClosedXML fixtures

- **Decision:** select only ClosedXML files under `Resource/Examples` and
  `Resource/Other/InlinedRichText`; exclude `Resource/TryToLoad/LO/**` and
  similar LibreOffice-sourced files.
- **Discarded alternative:** include every small `.xlsx` file in the ClosedXML
  test resources.
- **Reason:** the repository-level MIT license does not by itself establish the
  redistribution terms of third-party LibreOffice files. The selected files
  cover empty cells, hidden rows/columns and inline rich text without that
  uncertainty.

## 2026-11-27 — XML parity comparison rules

- **Decision:** `tools/xmlcmp.nim` ignores attribute order, namespace
  declarations, prefix names, comments and formatting whitespace by default.
  Element order, attribute values and non-whitespace text remain significant.
  `--exact-text`, `--keep-prefixes` and `--keep-namespace-declarations` restore
  the stricter behaviour.
- **Discarded alternative:** byte-for-byte XML comparison.
- **Reason:** different generators emit different prefixes, namespace
  declarations and indentation for the same OOXML document. Byte comparison
  would produce false negatives; the options still allow strict inspection.

## 2026-11-27 — Add a `nimble test` task

- **Decision:** define a `test` task in `xl.nimble` that runs `nim check` on the
  library and compiles/runs the XML parity unit test and the existing date
  test.
- **Discarded alternative:** keep invoking `nim c -r` manually.
- **Reason:** `AGENTS.md` requires `nimble test` after every change, but the
  baseline package defined only `example` and `sweep`. This documents the
  reference command change required by section 4.

## 2026-11-27 — Differential reference source and normalization

- **Decision:** precompute `tests/fixtures/reference.json` with calamine 0.38.0
  as the canonical numeric/date source and check every cell against openpyxl
  3.1.5. Raw dumps from both readers are retained. Source disagreements are
  curated in `differential_expectations.json` with a reason and a target task.
- **Discarded alternative:** generate the expected values only with openpyxl.
- **Reason:** openpyxl 3.1.5 exposes no sheets for Strict OOXML fixtures and
  treats elapsed-time formats as `timedelta`, while calamine reads both. Using
  two independent readers and recording their disagreements avoids mistaking a
  reference-tool limitation for an `xl` bug.

## 2026-11-27 — Curate baseline differential gaps instead of blessing them

- **Decision:** `tests/integration/tdifferential.nim` allows only the exact
  differences recorded in `differential_expectations.json`: Strict OOXML sheets
  invisible to `xl`, direct inline `<t>` strings dropped, and booleans returned
  as raw `1`/`0`. Each entry pins the expected and observed value and must be
  consumed exactly once.
- **Discarded alternative:** skip fixtures that `xl` reads differently.
- **Reason:** skipping hides regressions. A curated gap is visible, assigned to
  a later phase, and fails the test if it disappears or changes.

## 2026-11-27 — Fix non-terminating relationship ID allocation

- **Decision:** increment `n` in `XlRels.nextId` (`xl.nim`) after a collision.
- **Discarded alternative:** exclude the affected fixture from the differential
  corpus.
- **Reason:** `nextId` looped forever whenever `rId<len+1>` was already used,
  for example in `closedxml/inlined_richtext.xlsx` (IDs `rId3` and `rId6`).
  The one-line fix has no API impact and keeps the differential test from
  hanging.
