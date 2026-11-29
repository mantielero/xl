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
- [ ] **5.1b Typed differential and cell formats** — parse `numFmts`, `fonts`,
  `fills`, `borders`, `cellXfs` and `dxfs` into the existing `XlStyle` /
  `XlColor` types; expose add/update/remove operations with stable ids and
  parity tests against the fixture style sheets.
- [ ] **5.1c Rich strings** — expose run-level `rich text` (`rPr` + `t`) for
  shared strings and inline strings in the streaming reader and writer, with
  round-trip tests for the calamine and ClosedXML fixtures.
- [ ] **5.1d Writer integration and parity** — let `openStreamingWriter`
  import an `XlStylesDocument` (or a registry produced from it) so new files
  can reuse named styles, `dxfs` and theme colors; add XML parity tests against
  Excel/openpyxl reference files and update `docs/COMPAT.md`.
