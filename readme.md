# Xl

Xl is a pure Nim library to create, read and modify Open XML spreadsheet
(`.xlsx`) files.

[![test](https://github.com/mantielero/xl/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/mantielero/xl/actions/workflows/test.yml?query=branch%3Amain)

- Pure Nim dependencies: [zippy](https://github.com/guzba/zippy) (ZIP) and
  [`nimcrypto`](https://github.com/cheatfate/nimcrypto) (encryption/protection).
- Requires Nim 2.0.16 or newer.

## Features

- An ergonomic, **1-based** editor API (`xl/book/bookapi`) to create, read and
  edit `.xlsx`/`.xlsm`/`.xltx`/`.xltm` files; untouched parts are kept
  byte-for-byte (lossless round-trip).
- Cells: strings, numbers, dates (`1900` and `1904` systems), booleans, errors,
  formulas (normal, shared, array and **dynamic arrays**) and hyperlinks; ranges
  and collections.
- Rich strings, full styles (number format, font, fill, border, alignment,
  protection), named styles, theme and indexed colors; styles append to an
  opened file's `styles.xml` without disturbing existing records.
- Sheet structure: freeze/split panes, merge/unmerge, insert/delete rows and
  columns (with formula and range rewriting), row/column height/width/hidden/
  outline.
- Worksheet features: autofilter, data validation, conditional formatting,
  tables, images, charts (bar/column/line/pie/scatter), legacy comments,
  sparklines and print settings.
- Document properties (core, extended, custom) and sheet/workbook protection.
- **Streaming** reader (`xl/reader`) and **constant-memory** streaming writer
  (`xl/writer`) for large files.
- **Formula tooling**: an A1/R1C1/3D/structured-reference tokenizer and parser
  (`xl/formula/parser`), A1 reference rewriting for structural edits
  (`xl/formula/refs`) and Excel 2010+ function prefixing (`_xlfn.`).
- Reads password-encrypted workbooks (MS-OFFCRYPTO Agile 4.4).
- Preserves (on edit) pivot tables, slicers, form controls, OLE objects,
  external links, macros (`.xlsm`) and threaded comments.

## Installation

```sh
nimble install xl
```

Formula **evaluation** is a separate package, `xl_calc` (see below); the core
library only reads, writes and manipulates files.

## Examples

The public API is the v2 façade in `xl/book/bookapi` (import it directly, or
`import xl` to get everything). Indices are **1-based**, matching Excel.

Create a workbook:

```nim
import xl/book/bookapi

var workbook = newWorkbook("Hello World")
let sheet = workbook.active

sheet["A1"] = "English:"
sheet[1, 2] = "Hello"

workbook.save("hello_world.xlsx")
workbook.close()
```

Open, modify and save:

```nim
import xl/book/bookapi

var workbook = openWorkbook("filename.xlsx")
let sheet = workbook.active

# Read a value (Value -> asString/asFloat/asInt/asDateTime/...).
echo sheet["A1"].value.asString

# Write a value.
sheet["B2"] = 42

# Apply an immutable style (combine with `+`).
sheet["A1"].style = style(bold = true, fill = "#DDDDDD")
sheet["A1"].style = style(bold = true) + style(numFmt = "0.00")

workbook.save("another.xlsx")   # or save() to write in place, atomically
workbook.close()
```

Open password-encrypted files:

```nim
let workbook = openWorkbook("secret.xlsx", password = "hunter2")
```

Migrating existing v1 code? See [`docs/MIGRATING.md`](docs/MIGRATING.md).

### Streaming reader and writer

For large worksheets, read and write row by row with bounded memory:

```nim
import xl

# Constant-memory writer.
var writer = openStreamingWriter("data.xlsx")
writer.writeRow(1, @[textCell("Name"), textCell("Score")])
writer.writeRow(2, @[textCell("Ada"), numberCell(42)])
writer.close()

# Streaming reader.
var reader = openReader("data.xlsx")
for row in reader.sheet(0).rows:
  for cell in row.cells:
    if not cell.isEmpty:
      discard cell.value
reader.close()
```

The writer also accepts `arrayFormulaCell` / `dynamicArrayCell` for array and
dynamic-array formulas, and offers `setDataValidations`, `setConditionalFormatting`,
`setTables`, `setComments`, `setImages`, `setCharts`, `setSheetProtection` and
more.

### Formulas

```nim
import xl

# Tokenize and parse a formula (no evaluation).
let tokens = tokenizeFormula("SUM(A1:A3)")
let tree = parseFormula("SUM(A1:A3)")

# Qualify Excel 2010+ and dynamic-array functions for storage.
doAssert qualifyFormula("XLOOKUP(A1,B1,C1)") == "_xlfn.XLOOKUP(A1,B1,C1)"

# Rewrite references after inserting a row at the top.
let edit = XlRefEdit(axis: xraRow, operation: xroInsert, at: 0, count: 1)
doAssert rewriteFormula("A1+A2", edit) == "A2+A3"
```

More examples are in [`examples/`](examples/).

## Performance

For the fastest path when reading or creating a whole workbook, use the v2
editor (`openWorkbook` / `newWorkbook`) for a single sheet. The streaming
reader/writer (`xl/reader`, `xl/writer`) keeps memory bounded for files with
millions of rows. Benchmarks live in `bench/`.

## Documentation

- [`docs/xl.html`](docs/xl.html) — generated API reference (GitHub Pages serves
  `docs/`; `docs/index.html` redirects here). Regenerate with `nimble docs`.
- [`docs/theindex.html`](docs/theindex.html) — alphabetical symbol index.
- [`docs/bookapi.html`](docs/bookapi.html) — API reference for the v2 editor façade.
- [`docs/API-V2.md`](docs/API-V2.md) — the v2 API surface.
- [`docs/MIGRATING.md`](docs/MIGRATING.md) — migrating v1 code to the v2 API.
- [`docs/COMPAT.md`](docs/COMPAT.md) — feature matrix (read / write / preserve on
  save) with executable examples.
- [`docs/DECISIONS.md`](docs/DECISIONS.md) — design decisions and alternatives.
- [`changelog.md`](changelog.md) — release notes.

## Formula evaluation (`xl_calc`)

`xl_calc/` is a standalone package that evaluates formulas using the parser:
values and coercions, a core function library (`SUM`, `AVERAGE`, `MIN`, `MAX`,
`COUNT`, `IF`, `AND`, `OR`, `ROUND`, `ABS`, `SQRT`, `MOD`, `LEN`, `UPPER`,
`TRIM`, `IFERROR`, ...), and a cell dependency graph with topological ordering.
See [`xl_calc/readme.md`](xl_calc/readme.md).

```nim
import xl_calc

doAssert evaluateFormula("SUM(1,2,3)").number == 6
```

## Package layout

The package follows the standard Nimble layout: `xl.nimble` declares
`srcDir = "src"`, the public entry point is `src/xl.nim`, and public submodules
live under `src/xl/`. Tests are in `tests/`, examples in `examples/`, benchmarks
in `bench/` and the evaluator in `xl_calc/`.

## License

See [license.txt](license.txt).

Copyright (c) Chen Kai-Hung, Ward. All rights reserved.
