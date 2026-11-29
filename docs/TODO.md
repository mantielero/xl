# Task breakdown

This file splits the large Phase 5 items from `AGENTS.md` into independently
committable tasks. A sub-task is only marked done when its unit/integration
tests pass in `nimble test`; Phase 5.1 itself stays unchecked until all four
sub-tasks are merged.

## Phase 5.1 — Full styles

- [x] **5.1a Style-sheet and theme document** — `src/xl/styles.nim`,
  `XlStylesDocument`: typed `cellXfs` / `cellStyleXfs` metadata, named styles,
  raw `dxfs`, indexed colors and theme color slots; edits use the span-based
  DOM so unmodified subtrees and unmodified package parts stay byte-identical.
  Tests: `tests/unit/tstyles.nim`.
- [x] **5.1b Typed differential and cell formats** — `numFmts`, `fonts`,
  `fills`, `borders`, `cellXfs` and `dxfs` parse into the existing `XlStyle` /
  `XlColor` types. Interning deduplicates records; add/update/clear keep ids
  stable by replacing records instead of shifting them. Tests in
  `tests/unit/tstylesformats.nim` round-trip all 164 `dxfs` of the
  conditional-formatting fixture and check raw subtrees and other parts.
- [x] **5.1c Rich strings** — `src/xl/richtext.nim` parses `<r><rPr>...<t>` runs
  from tokenizer events into the legacy `XlRiches` type. `XlStreamCell.riches`
  exposes runs for shared and inline strings in all three `sharedStrings` modes;
  `richTextCell` writes runs as `<is>` or `<si>` with the shared font serializer.
  Tests in `tests/unit/trichtext.nim` cover chunk boundaries, Strict prefixes,
  phonetic runs, both reader fixtures and writer round-trips.
- [x] **5.1d Writer integration and parity** — `XlWriteOptions.stylesDocument`
  lets `openStreamingWriter` reuse an open `XlStylesDocument`. `registerStyle`
  delegates to it, `close` writes its serialized styles and theme, and the
  package emits the theme relation and override. Tests in
  `tests/unit/twriterstyles.nim` check parity against openpyxl fixtures with
  named styles and 164 differential formats.
