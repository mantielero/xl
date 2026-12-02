Unreleased
----------
* Reorganise the package to the canonical Nimble layout and refresh the docs.
  Remove the root `xl.nim` compatibility shim: the single public entry point is
  `src/xl.nim` (`srcDir = "src"`); tests, examples and benchmarks import `xl`
  from `src/` (examples via `examples/config.nims`). Add the `nimble docs` task
  that generates the API reference into `docs/` (GitHub Pages root,
  `docs/index.html` → `docs/xl.html`) and refresh the 2022 `docs/xl.html`.
  Fix several `runnableExamples` that did not compile (missing imports, name
  clashes, `defer` at top level, a wrong DOM path), so the whole documentation
  builds and its examples pass. Expand the `xl`/readme docs.
* Fix package layout. `xl.nimble` now sets `srcDir = "src"` and skips the
  `xl_calc` subdirectory. Previously `nimble install` shipped only `xl.nim` and
  `xl.nimble`, so the installed package could not resolve `xl/legacy` or
  `xl/formula/parser`; it now installs the full `src/` tree (31 files). CI runs
  the `xl_calc` package tests in the `linux-full` job.
* Add Phase 7.6 evaluator package `xl_calc`. A standalone package under
  `xl_calc/` (its own `xl_calc.nimble`) builds on `xl/formula/parser`:
  `xl_calc/values` (values and coercions), `xl_calc/eval` (`evaluate`/
  `evaluateFormula` with a core function set and an `XlCalcContext` for
  cells/ranges/names) and `xl_calc/deps` (dependency graph and topological
  order). It is out of the `xl` core.
* Add Phase 7.4 formula parser. `xl/formula/parser.nim` provides
  `tokenizeFormula` and `parseFormula` for numbers, strings, booleans, errors,
  A1/R1C1/3D/external/structured references, function calls and array constants,
  with Excel operator precedence and positioned errors. Tests in
  `tests/unit/tformulaparser.nim`; every formula in the licensed corpus parses.
* Add Phase 7.5 `fullCalcOnLoad` write option. The streaming writer emits
  `<calcPr calcId="124519" fullCalcOnLoad="1"/>` by default (option
  `XlWriteOptions.fullCalcOnLoad`, on by default) so Excel recalculates on open;
  the fragment matches jmcnamara/XlsxWriter. Tests in `tests/unit/tfullcalc.nim`.
* Add Phase 7.3b dynamic-array writing. `dynamicArrayCell`/`textDynamicArrayCell`
  write a formula as `t="array"` plus `cm="1"` and make the writer emit
  `xl/metadata.xml` (XLDAPR) with its content type and the workbook
  `sheetMetadata` relationship, matching jmcnamara/XlsxWriter and
  rust_xlsxwriter output. Tests in `tests/unit/tdynamicarray.nim`.
* Add Phase 7.3a array-formula writing and legacy preservation.
  `arrayFormulaCell`/`textArrayFormulaCell` write legacy CSE array formulas as
  `<f t="array" ref="...">`; the legacy path now parses and re-emits
  `t="array"`/`ref` (fixing silent data loss on unrelated edits) and rewrites
  the range on structural edits. Tests in `tests/unit/tarrayformula.nim`.
* Add Phase 7.2 modern-function prefixes. `xl/formula/future.nim` provides the
  `_xlfn.`/`_xlfn._xlws.`/`_xlpm.` tables and `qualifyFormula`/
  `qualifyLambdaParameters`. The streaming writer (option
  `qualifyFutureFunctions`, default on) and the legacy save path prefix cell
  formulas, and data-validation/conditional-formatting formulas are qualified,
  so Excel no longer shows `#NAME?`.
* Close Phase 7.1 reference rewriting. Structural edits now also rewrite table
  `ref`/`autoFilter`/`sortState` ranges and drawing `from`/`to` anchors through
  their parts, restoring untouched parts byte-identically. `tests/unit/trefdom.nim`
  covers tables and drawings; AGENTS marks Phase 7.1 complete.
* Add Phase 7.1c DOM range rewriting. Structural edits also rewrite
  data-validation and conditional-formatting `sqref`/formula ranges and
  sheet-scoped defined names; shifts clamp at Excel's row/column limits.
  `tests/unit/trefdom.nim` covers the licensed fixtures. Table parts and drawing
  anchors follow in 7.1d/e.
* Add Phase 7.1a/b formula reference rewriting. `xl/formula/refs.nim` exposes
  `rewriteFormula`/`rewriteReference` plus the `XlRefEdit` descriptor, and
  legacy `insertRow`/`deleteRow`/`insertCol`/`deleteCol` now rewrite the
  formulas of cells that belong to the edited sheet (`#REF!` for deleted
  targets). Other reference-bearing ranges remain Phase 7.1c.
* Close Phase 6.2 sheet and workbook protection. COMPAT, PARITY, TODO, DECISIONS
  and AGENTS record typed legacy/streaming protection, modern hash attributes and
  the legacy XOR plus modern SpreadsheetML hash helpers.
* Add Phase 6.2c protection hash helpers. `xl/protection.nim` provides
  legacy XOR sheet/workbook password hashing/verification and modern
  SpreadsheetML protection hash generation/verification (SHA-512/SHA-384/
  SHA-256/SHA-1) with known-vector tests.
* Add Phase 6.2b stream protection support. `XlStreamSheet.protection` and
  `XlReader.workbookProtection` expose typed sheet/workbook protection;
  `XlStreamingWriter.setSheetProtection`/`setWorkbookProtection` emit
  schema-ordered protection elements. `tests/unit/tprotection.nim` covers
  stream round-trip and reading legacy-written protection.
* Add Phase 6.2a legacy protection fields. `XlSheetProtection` reads/writes
  modern hash attributes (`algorithmName`, `hashValue`, `saltValue`,
  `spinCount`); `XlWorkbookProtection` adds typed workbook protection with
  snapshot-preserving legacy save wiring and public accessors.
* Close Phase 6.1 encrypted OOXML reading docs. COMPAT, PARITY, TODO, DECISIONS
  and AGENTS record Agile 4.4 read support, diagnosed non-Agile version errors
  and hardening limits.
* Harden Phase 6.1 encrypted reading. CFB and decrypted package paths enforce
  size/chain limits and malformed encrypted containers fail with typed errors;
  `tests/unit/tencrypted.nim` covers missing streams and invalid inputs.
* Add Phase 6.1b diagnosed errors for non-Agile MS-OFFCRYPTO versions.
  Unsupported encryption containers report a clear `XlCryptoFormatError` with
  the detected major.minor version; Standard/CryptoAPI decryption remains
  unsupported. `tests/unit/tencrypted.nim` covers generated 2.2/3.2/4.2 cases.
* Add Phase 6.1a Agile encrypted OOXML reading. `nimcrypto` is a pure Nim
  dependency; `src/xl/cfb.nim` reads minimal CFB streams and
  `src/xl/offcrypto.nim` decrypts MS-OFFCRYPTO Agile (4.4) packages.
  `openPackage`, `openReader` (`XlReaderOptions.password`) and legacy
  `load(password=...)` accept encrypted `.xlsx` files; wrong/missing passwords
  raise `XlCryptoPasswordError`. `tests/unit/tencrypted.nim` covers the path
  with an in-test generated encrypted package.
* Move macOS compat smoke tests to on-demand `workflow_dispatch` (`run_macos`);
  Linux full tests, sanitizers and Windows compat remain on push/PR.
* Reduce CI cost: Linux runs the full test suite on Nim 2.0.16/2.2.14 plus
  sanitizers; Windows runs `nimble testCompat` on Nim 2.0.16/2.2.14 for
  OS-compatibility smoke coverage (file I/O, ZIP/OPC, streaming, round-trip,
  CLI, parallel read, contracts). Add Nimble package caching and document the
  policy in `AGENTS.md` and `docs/DECISIONS.md`.
* Close Phase 5.10 sparklines. `docs/COMPAT.md`, `tests/PARITY.md` and
  `docs/DECISIONS.md` document read, write and preservation support with an
  Excel-shaped synthetic reference based on licensed fixtures.
* Add `setSparklines` to the streaming writer. Typed x14 sparkline groups are
  emitted with escaped formulas and cell references, merged into any raw
  worksheet `<extLst>` and validated before writing.
* Add typed sparkline reading to the streaming reader. `XlStreamSheet.sparklines`
  exposes groups, axis modes, colours, source formulas and destination cells
  parsed from worksheet x14 extensions without building a worksheet DOM.
* Fix: legacy `save` now restores the original worksheet-level `<extLst>` bytes
  after a cell edit, so x14 sparklines and other opaque extensions survive
  byte for byte; nested rule-level extension lists are not affected.
* Pin Phase 5.10a sparkline preservation in `tests/unit/tsparklines.nim`.
* Close Phase 5.9 document properties. `docs/COMPAT.md` and `tests/PARITY.md`
  document read, write and preservation support, with tests in
  `tests/unit/tdocprops.nim`.
* Add `setProperties` to the streaming writer. Core, extended and custom
  document properties are emitted on close with escaped values, OPC metadata
  and validation; XML parity and typed round-trip tests cover all four custom
  value kinds.
* Add typed document properties to the streaming reader:
  `XlReader.properties` exposes core, extended and custom values, with a
  `readDocumentProperties` option to skip them.
* Fix: legacy `save` no longer rewrites `docProps/core.xml` and
  `docProps/app.xml` when document properties were not changed, preserving
  unknown fields, empty elements and the original XML declaration.
* Pin Phase 5.9a document-property preservation in `tests/unit/tdocprops.nim`.
* Close Phase 5.8 preserve-only features. `docs/COMPAT.md` and `tests/PARITY.md`
  document macro-enabled and opaque OPC part preservation, with tests in
  `tests/unit/tpreserve.nim`.
* Pin Phase 5.8d preservation of slicers, form controls, ActiveX binaries and
  OLE embeddings, including their worksheet, drawing and workbook
  relationships.
* Pin Phase 5.8c pivot preservation: pivot table, cache definition, cache
  records and their relationship chain survive a legacy cell edit byte for
  byte.
* Preserve macro-enabled workbooks on edit: `vbaProject.bin` bytes,
  relationships and content types are kept, and legacy `save` now selects the
  macro-enabled workbook MIME for `.xlsm` paths.
* Pin Phase 5.8a external-link preservation: the licensed `calamine/errors.xlsx`
  parts, relationships and content types survive a legacy cell edit byte for
  byte.
* Close Phase 5.7 charts. Preservation, typed reading, streaming writing of
  bar/column, line, pie and scatter charts, and documentation are complete;
  `docs/COMPAT.md` includes an executable chart example.
* Extend `setCharts` with bar/column, pie and scatter charts and mixed-drawing
  support alongside images, tables and notes.
* Add `setCharts` to the streaming writer. Line charts are emitted with typed
  anchors, series references, chart/drawing relations and content types;
  parity and validation tests cover the licensed six-chart fixture.
* Add a typed chart reader. `sheet.charts` exposes chart type, title, series,
  references, anchor geometry and raw XML; `readChartData` makes chart part
  bytes opt-in. Tests cover the licensed six-chart fixture, option handling,
  chart-only drawings and malformed chart parts.
* Verify Phase 5.7a chart preservation. All six licensed chart parts, drawing
  relationships and a synthetic `externalData` part survive a legacy cell edit
  byte for byte. Tests are in `tests/unit/tcharts.nim`.
* Close Phase 5.6 images. The feature matrix, parity list and phase checklist
  now record image preservation, typed reading, header sizes, `setImages` and
  the `XlSheet.copy` contract.
* Pin Phase 5.6f `XlSheet.copy` drawing behaviour. Copied sheets drop drawings
  and legacy drawings while the original keeps its image and note parts byte for
  byte. Tests are in `tests/unit/timages.nim`.
* Add Phase 5.6e streaming image writing. `setImages` emits drawings, media,
  relationships and content types with XML parity and coexistence with tables
  and notes. Unspecified reader anchor fields are now -1 instead of zero. Tests
  are in `tests/unit/timages.nim`.
* Add Phase 5.6d image dimension helpers. `imageSize` reads PNG, JPEG, GIF and
  BMP headers with strict bounds and dedicated errors. Tests are in
  `tests/unit/timagedims.nim`.
* Add Phase 5.6c typed image reading. `sheet.images` exposes anchor kinds, EMU
  geometry, relationship-resolved media parts and raw anchor XML; image bytes
  are opt-in via `readImageData`. Tests are in `tests/unit/timages.nim`.
* Verify Phase 5.6b synthetic image anchor preservation. `oneCellAnchor`,
  `absoluteAnchor` and PNG/JPEG/GIF media headers derived from the licensed BMP
  fixture survive a legacy cell edit byte for byte. Tests are in
  `tests/unit/timages.nim`.
* Verify Phase 5.6a image preservation. Drawing XML, relationships, BMP media,
  chart parts and content types survive a legacy cell edit in three licensed
  fixtures. Tests are in `tests/unit/timages.nim`.
* Verify Phase 5.5d threaded comment preservation. Synthetic threaded-comment,
  person and extension parts survive a legacy edit byte for byte or
  semantically; creation remains intentionally out of scope. Tests are in
  `tests/unit/tcomments.nim`.
* Add Phase 5.5c legacy note writing. `setComments` emits comments, VML and
  OPC bookkeeping with XML parity against the licensed fixture, raw rich text
  and shape preservation, validation, reader round-trip and coexistence with
  tables. Tests are in `tests/unit/tcomments.nim`.
* Add Phase 5.5b typed legacy note reading. `sheet.comments` exposes authors,
  references, author ids, shape ids, part names and decoded run text from
  related comment parts. Tests are in `tests/unit/tcomments.nim`.
* Verify Phase 5.5a legacy note preservation. Comment and VML parts,
  `<legacyDrawing>` fragments, relationships and content types survive a cell
  edit in the licensed openpyxl fixture. Tests are in
  `tests/unit/tcomments.nim`.
* Verify Phase 5.4c table coexistence. Two tables coexist with AutoFilter,
  validation, conditional formatting, defined names and structured-reference
  formulas, with correct schema order, OPC parts and legacy preservation.
  Tests are in `tests/unit/ttables.nim`.
* Add Phase 5.4b streaming table writer. `setTables` emits `tableN.xml` parts,
  worksheet `<tableParts>`, relationships and content types with XML parity
  against the licensed fixture. Tests are in `tests/unit/ttables.nim`.
* Add Phase 5.4a table reading and preservation. The streaming reader exposes
  typed `XlTable`, `XlTableColumn` and `XlTableStyleInfo` records resolved from
  worksheet table relationships, and legacy edits keep table parts unchanged.
  Tests are in `tests/unit/ttables.nim`.
* Add Phase 5.3d defined names and rule coexistence tests. Custom and built-in
  names share one deduplicated block with data validation and conditional
  formatting, preserved across a legacy edit. Tests are in
  `tests/unit/tdefinednames.nim`.
* Add Phase 5.3c conditional formatting compatibility. `setConditionalFormatting`
  now writes `containsText`, `top10`, `aboveAverage`, `duplicateValues` and
  `uniqueValues` rules, preserving their comparison and average attributes.
  The parity test round-trips all 30 rules in the openpyxl fixture.
* Add Phase 5.3b conditional formatting core. The streaming reader exposes
  typed `XlConditionalFormatting` and `XlCfRule` records; the writer adds
  `setConditionalFormatting` and `setWorksheetExtensions`. x14 `<extLst>`
  fragments can be copied verbatim at rule and worksheet level. Tests are in
  `tests/unit/tconditionalFormatting.nim`.
* Add Phase 5.3a data validation. The streaming reader exposes typed
  `XlDataValidation` rules; the writer adds `setDataValidations`. Decoded XML
  attribute values now have stable per-attribute storage in the tokenizer.
  Tests are in `tests/unit/tdataValidations.nim` and `tests/unit/txmlio.nim`.
* Add Phase 5.2e print areas and titles. The streaming reader exposes typed
  `printArea` and `printTitles` views; the writer adds `setPrintArea`,
  `setPrintTitles` and `setDefinedNames`, with built-in print names sharing the
  workbook `<definedNames>` block with `_xlnm._FilterDatabase`. Tests are in
  `tests/unit/tprintareas.nim`.
* Add Phase 5.2d page setup, margins, headers and footers. The streaming reader
  exposes `XlPrintOptions`, `XlPageMargins`, `XlPageSetup` and `XlHeaderFooter`;
  the writer adds `setPrintOptions`, `setPageMargins`, `setPageSetup` and
  `setHeaderFooter` with once-only escaping of header/footer codes. Tests are
  in `tests/unit/tpagesetup.nim`.
* Add Phase 5.2c hidden rows/columns and outline. The streaming reader exposes
  `collapsed`, `XlOutlinePr` and `XlSheetFormatPr`; the writer adds
  `setColumns`, `setOutlinePr`, `setSheetFormatPr` and `XlWriteRowOptions`
  overloads that keep the existing height API. Legacy gains typed row/column
  outline accessors. Tests are in `tests/unit/thiddenoutline.nim`.
* Add Phase 5.2b AutoFilter. The streaming reader exposes `XlAutoFilter` and
  typed filter columns; the writer adds `setAutoFilter` with value/custom
  filters, verbatim x14 extensions and the hidden `_xlnm._FilterDatabase` name.
  Tests are in `tests/unit/tautofilter.nim`.
* Add Phase 5.2a sheet views and panes. The streaming reader exposes
  `XlSheetView`, `XlPane` and `XlSelection`; the writer adds `writeSheetViews`
  and `freezePanes`. Tests are in `tests/unit/tviews.nim`.
* Add Phase 5.1d writer style integration. `XlWriteOptions.stylesDocument`
  lets a streaming writer reuse an existing style document: `registerStyle`
  preserves equal ids, `close` writes the serialized styles and theme, and the
  package includes the theme content type and relationship. Tests are in
  `tests/unit/twriterstyles.nim`.
* Add Phase 5.1c rich strings. `src/xl/richtext.nim` parses `<rPr>` + `<t>` runs
  into `XlRiches`; `XlStreamCell.riches` exposes them for shared and inline
  strings in all reader modes and `richTextCell` writes them in inline or
  shared-string mode. Font serialization is shared with the style writer.
  Tests are in `tests/unit/trichtext.nim`.
* Add Phase 5.1b typed style formats. `xl/styles` resolves `cellXfs` and `dxfs`
  to `XlStyle`, interns number formats/fonts/fills/borders and supports
  add/update/clear operations that preserve record ids. The streaming writer's
  format serializers are now public and preserve explicit false flags such as
  `<b val="0"/>`. Tests are in `tests/unit/tstylesformats.nim`.
* Add Phase 5.1a style and theme document support in `src/xl/styles.nim`:
  typed access to `cellXfs`, `cellStyleXfs`, named styles, `dxfs`, indexed
  colors and theme color slots, with edits that preserve unmodified XML
  subtrees and package parts byte-for-byte. `xmlio/spandom` gains a public
  `serializeNode` helper, and `docs/TODO.md` records the remaining 5.1b–5.1d
  tasks. Tests are in `tests/unit/tstyles.nim`.
* Add Phase 4.4 compatibility documentation in `docs/COMPAT.md`. It records the
  final Phase 4 feature matrix for read, write and preserve-on-edit across the
  legacy, OPC, streaming and typed APIs, and lists the Phase 5–7 gaps. Add
  `examples/compat.nim` so every documented example is compiled and executed by
  `nimble example`; remove unused imports and `result` shadowing warnings in
  `tools/xl_cli.nim` discovered by that run.
* Add Phase 4.3 command-line utilities in `tools/xl_cli.nim`: `info`, `dump`,
  `to-csv`, `diff` and `validate`. Commands are exposed as pure functions
  (`infoText`, `dumpText`, `csvText`, `diffText`, `validateText`, `runCli`) so
  they can be tested without subprocesses. `--sheet` accepts a name or a
  one-based index; CSV fields are quoted when needed; `diff` keys are
  `<sheetIndex>!<A1>` and returns exit code 1 when workbooks differ. Add
  `tests/integration/tcli.nim`.
* Add Phase 4.2 font-free autofit in `xl/util/autofit.nim`. Embedded glyph
  advances for Calibri 11 and Arial 11 drive the ECMA-376 column-width formula;
  CJK code points use double width and explicit line breaks set row heights.
  `setColumnWidths` and an optional `height` argument on `writeRow` expose the
  primitives, and `writeSheet` applies both when passed
  `XlAutoFitOptions(enabled: true)`. Add `tests/unit/tautofit.nim`.
* Fix the intermittent SIGSEGV in the parallel reader on Windows with Nim
  2.0.16. Worker errors are now copied into fixed-size slots allocated by the
  caller instead of being allocated in the worker and freed after
  `joinThreads`; with `--mm:orc` on that compiler `allocShared` uses the calling
  thread's heap, so the old pattern corrupted its free list. `ParallelJob` also
  carries only scalar reader options, keeping every GC-managed value out of the
  worker. `tests/integration/tparallel.nim` adds a long-message error case.
* Add Phase 4.1 typed sheet mapping in `xl/typemap.nim`. `toSheet` converts
  object/tuple sequences into an `XlSheetData` value and `writeSheet` streams it
  through the constant-memory writer; `fromSheet` rebuilds `seq[T]` from a
  streaming worksheet. Headers default to field names, match case-insensitively
  and can be renamed with `{.xlColumn: "Name".}` inside an `xlType:` block or
  an explicit `xlColumnName` overload. `Option[T]` maps to a new self-closing
  empty cell (`wckEmpty`/`emptyCell`) and back to `none`/`some`. `DateTime` and
  `Time` use UTC Excel serials with a date number format; reading also accepts
  ISO and serial text. Add `tests/unit/ttypemap.nim` and document the Nim
  pragma/tuple limitations in `docs/DECISIONS.md`.
* Keep caller-owned GC-managed strings out of parallel reader workers in
  `xl/reader/parallel.nim`. `ParallelJob` now carries the worksheet path and
  `tempDir` as shared C strings and each worker rebuilds its own `string`
  values before opening the reader; this avoids cross-thread reference-count
  updates that intermittently corrupted Nim's shared allocator on Windows with
  Nim 2.0.16. Workers also flush the per-thread ORC root array on exit so memory
  checkers report no leaks. `tests/integration/tparallel.nim` now repeats the
  worker-error path 25 times and exercises a non-empty `tempDir` in mmap mode.
* Add optional parallel block compression for streamed ZIP entries in
  `xl/zipdeflate.nim` and `xl/zipwriter.nim`. `beginDeflatedEntry` compresses
  independent 1 MiB blocks with up to eight workers and joins them into a valid
  DEFLATE stream; `XlZipWriter` keeps the same bounded-memory API for stored
  entries. The streaming writer enables compression by default and exposes
  `compression`, `compressionLevel`, `compressionBlockSize` and
  `compressionThreads` in `XlWriteOptions`. Add `zipCrc32Ptr` and
  `validateDeflateStream` helpers in `xl/zipio.nim`, fix inflation of a final
  empty stored block, and add unit tests in `tests/unit/tzipdeflate.nim` plus
  compression-mode coverage in `tests/unit/tstreamingwriter.nim`. Benchmarks and
  the decision are recorded in `bench/RESULTS.md` and `docs/DECISIONS.md`.
* Add XML parity tests for the streaming writer against Excel-authored
  fixtures. `tests/integration/tparity.nim` covers boolean, error, formula,
  numeric and shared-string cells, styles, `tableParts`, `dataValidations`,
  `mergeCells`, `conditionalFormatting` and package parts, using the Phase 0
  XML harness with documented projections (`tests/PARITY.md`). The comparison
  found and fixed an incorrect content type for `docProps/app.xml` in
  `[Content_Types].xml`.
* Add exact numeric formatting in `xl/writer/numbers.nim`. Floats now use
  Nim's Dragonbox-based round-trip formatter appended directly to the output
  buffer, producing the same canonical lexical form on Nim 2.0.16 and 2.2.14
  and rejecting NaN and infinity. `numberCell` keeps integer inputs exact
  instead of converting them to binary64, writes them with a stack buffer and
  adds `XlWriteOptions.largeIntegersAsText` to preserve integers above 2^53 as
  inline or shared strings. Unsigned values above `high(int64)` keep their
  exact decimal text. Add unit and writer tests and record the before/after
  benchmarks in `bench/RESULTS.md`.
* Add Excel limit validation in a reusable `xl/writer/limits.nim` module. The
  streaming writer now rejects row numbers above 1,048,576, column numbers above
  16,384, cell values longer than 32,767 characters and invalid sheet names
  (empty, longer than 31 characters or containing `[]:*?/\`). Public helpers
  expose the limits and allow validating a whole list of sheet names with
  case-insensitive duplicate detection. Character counts use Unicode code
  points rather than UTF-8 bytes. `XlWriteError` moved to the limits module and
  remains re-exported by the writer entry points.
* Add ECMA-376 ordering for worksheet-level elements in the streaming writer.
  `XlSheetElementKind` lists all `CT_Worksheet` children in schema sequence and
  `writeSheetElement` buffers them by kind, emitting them before or after
  `sheetData` as appropriate regardless of the order in which callers add them.
  `setDimension` is a convenience helper. Buffered elements are bounded to
  16 MiB; repeated `conditionalFormatting` elements are allowed, other single
  elements are rejected on duplication, and malformed fragments are validated.
  Add ordering, parity, prefixed-name, empty-sheet and validation tests.
* Add a constant-memory streaming writer. `openStreamingWriter` writes ascending
  rows directly into a streamed ZIP entry using data descriptors and an
  incremental CRC32, so neither the worksheet nor the archive is buffered in
  memory. Text is written as `inlineStr` by default or staged in a temporary
  `sharedStrings.xml` with `wsmSharedTemp`. Cells carry typed values, optional
  style ids and formula text. Add a reproducible benchmark against the legacy
  writer: peak RSS stays around 5.7 MiB from 10k to 100k rows while legacy
  grows from 533 MiB to 5.3 GiB; the trade-off is larger output because the
  streamed entry is stored, not deflated. Generated files open cleanly in
  LibreOffice in both string modes.
* Add `XlFormatRegistry` for the constant-memory writer. It deduplicates number
  formats, fonts, fills, borders and complete cell formats, assigns stable
  `cellXfs` ids and serializes a complete `xl/styles.xml`; `flush` writes that
  part to a ZIP archive. Alignment and protection are inline children of the
  deduplicated format. The registry reuses the existing public `XlStyle` types
  and is re-exported from `xl/writer`. Add unit tests for deduplication,
  built-in and custom number formats, all style components, XML escaping, ZIP
  flush and parity with the legacy default styles.
* Add streaming differential tests against the curated calamine/openpyxl
  reference: all 25 fixtures, 42 worksheets and 2980 cells match with no
  curated differences, including Strict OOXML sheets. The XML tokenizer now
  normalizes literal CRLF and CR to LF in text, attributes and CDATA as XML 1.0
  requires; numeric character references keep their CR. Add unit tests for
  end-of-line normalization across chunk boundaries.
* Add parallel per-sheet streaming reads. `readSheetsParallel` distributes whole
  worksheets among explicit workers, each with its own `XlReader`, and
  `summarizeSheetsParallel` returns bounded per-sheet statistics in workbook
  order. Worker errors are propagated after all threads are joined. Add
  `XlReaderOptions.readSheetMetadata` so row-only readers can skip the initial
  metadata pass; the parallel helpers enable it automatically. Builds without
  `--threads:on` use a sequential fallback. Integration tests compare parallel
  and sequential rows with 1, 3 and 16 workers and check error propagation;
  `bench/RESULTS.md` records the measured speedup. The callback type
  `XlParallelRowProc` is `{.gcsafe, nimcall.}` and receives an opaque `context`
  pointer: results and errors are stored in `allocShared` memory so no GC-managed
  reference crosses the thread boundary, which avoids races on macOS and
  Windows.
* Use an internal decimal parser in the streaming reader. It combines Clinger's
  short-decimal fast path with the Eisel-Lemire algorithm from `fast_float`
  (Apache-2.0) and falls back to the standard parser for non-decimal forms and
  more than 19 significant digits. `tests/unit/tfastfloat.nim` compares one
  million random decimals and the main edge cases bit for bit with `strtod`;
  `bench/nim/bench_number_parse.nim` records the measurements in
  `bench/RESULTS.md`.
* Add worksheet metadata to the streaming reader: `XlStreamSheet` now exposes
  visibility, declared dimension, merged ranges, column definitions and defined
  names, while `XlStreamRow` carries `hidden` and `outlineLevel`. Add helpers
  `isHidden`, `isColumnHidden`, `definedNamesFor` and `mergedRangeAt`. Metadata
  is collected in bounded tokenizer passes; tests cover hidden/very hidden
  sheets, Strict dimensions, prefixed `<col>` elements, hidden rows and merges.
* Add formula reading to the streaming reader. `XlStreamCell` now exposes
  `formulaType`, `formulaRef`, `sharedIndex`, `hasFormula` and `cachedValue`.
  Normal, shared and array formulas are distinguished; shared masters are
  cached per sheet and dependents are expanded by translating relative A1
  references while preserving absolute `$` markers, string literals, quoted
  sheet names, function names, defined names and structured references.
  Integration tests cover calamine/POI/Strict fixtures and crafted edge cases.
* Add date support to the streaming reader. Numeric cells whose style uses a
  built-in date/time `numFmtId` (14–22, 45–47) or a custom date format code are
  returned as `sctDate`; `dateTimeValue` converts serials to UTC using the
  workbook's 1900/1904 date system, while ISO `t="d"` values (including timezone
  offsets) are normalized to UTC. `timeValue` returns the same instant as
  `Time`, and `XlStreamCell.date1904` exposes the detected date system.
  Integration tests cover the calamine date fixture, Strict OOXML ISO dates,
  crafted built-in/custom styles, 1904 serials, elapsed-time formats and
  malformed inputs.
* Add three `sharedStrings` modes to the streaming reader via
  `XlReaderOptions(sharedStrings: ...)`: eager `ssmMemory` (default), lazy
  decoding from an offset index (`ssmLazy`), and a memory-mapped temporary file
  (`ssmMmap`). All modes decode rich-text runs, entities, OOXML `_xHHHH_`
  escapes and skip phonetic `rPh` text; mmap files are removed on `close`.
  Integration tests in `tests/integration/tstream.nim` check that the modes
  agree and that no temporary file is left behind.
* Fix XML tokenizer BOM handling: the BOM is now stripped once when encoding is
  validated, instead of skipping three bytes whenever `pos` is zero. A buffer
  compaction could reset `pos` to zero mid-document and make the tokenizer eat
  the first three bytes of the next tag. Absolute span offsets now account for
  the stripped BOM; `tests/unit/txmlio.nim` checks 1-, 7-, 4096- and 64 KiB
  chunks over a compacted 360 KiB document.
* Fix UTF-8 ZIP entry name validation: `validateUtf8` returns `-1` for valid
  input, so archives written with the UTF-8 flag were rejected. Add valid and
  invalid UTF-8 name regression tests in `tests/unit/tzipio.nim`.
* Add an additive streaming reader in `src/xl/reader.nim`, exposed from both
  public entry points. `openReader(path)` discovers worksheets without loading
  them into a DOM, and `for row in sheet.rows` yields typed cells with decoded
  shared/inline strings, formulas, gaps, generated A1 references and empty rows.
  Integration tests in `tests/integration/tstream.nim` stream the whole fixture
  corpus and check numeric, boolean, error, shared-string, inline-string, date,
  Strict OOXML and crafted `str` cells.
* Add lossless round-trip integration tests in `tests/integration/troundtrip.nim`:
  every fixture is saved unchanged and after one dirty metadata part, with all
  clean ZIP entries compared by raw compressed bytes; a real cell-value edit
  changes only its worksheet.
* Move the implementation under `src/`: `src/xl/legacy.nim` keeps the baseline
  API, `src/xl.nim` re-exports it as the package entry point, and a root
  `xl.nim` shim preserves direct checkout compilation. Add
  `tests/contract/tsrc.nim`; the existing golden contract test still passes.
* Add a DOM-free XML tokenizer and a span-based DOM in `src/xl/xmlio/`, with entity,
  namespace, Strict OOXML, BOM, chunk-boundary, fuzz and raw-preservation tests
  in `tests/unit/txmlio.nim`. Fix chunk boundaries where a `<`, `</` or
  attribute name ends exactly at the end of an input chunk. Add a reproducible
  tokenizer/spandom benchmark in `bench/bench_xmlio.py` and record the decision
  in `docs/DECISIONS.md`.
* Install Nim in CI with `jiro4989/setup-nim-action@v2`, fixing the Windows
  `SSL_library_init` failure in choosenim, and show the `test` workflow badge in
  `readme.md`.
* Add dirty tracking to the OPC layer with `markDirty`/`save`; unchanged ZIP
  entries are copied as compressed bytes without recompression, with unit tests
  in `tests/unit/tdirty.nim`.
* Add an OPC layer in `src/xl/opc.nim` with content-type resolution, relationship
  parsing, relative target resolution and raw-byte access to unknown parts,
  with unit tests in `tests/unit/topc.nim`.
* Add a streaming ZIP layer in `src/xl/zipio.nim` with mmap central-directory
  parsing, ZIP64, stored/deflate entries, data descriptors, incremental CRC32,
  security limits and unit tests in `tests/unit/tzipio.nim`.
* Add executable golden tests for the frozen public API in `tests/contract/tgolden.nim`.
* Record the baseline commit and the source-layout discrepancy in `upstream/BASELINE.md`.
* Remove the donation and PayPal messages from `readme.md`.
* Add CI for Linux, macOS and Windows with Nim 2.0.16 and 2.2.14.
* Add an AddressSanitizer and UndefinedBehaviorSanitizer CI job.
* Raise the minimum supported Nim version to 2.0.16.
* Add reproducible baseline benchmarks for readers and writers in `bench/`.
* Fix non-terminating relationship ID allocation when a workbook uses
  non-contiguous `rId` values.

Version 1.1.0
-------------
* Optimize the code.
* Fix bug to compile with --mm:arc or --mm:orc.
* Keep outlineLevel, thickTop, thickBot etc. attributes of a row.

Version 1.0.1
-------------
* Add sheet() proc to get the base sheet of cell/range/collection objects.
* Fix small bug.

Version 1.0.0
-------------
* Initial release.
