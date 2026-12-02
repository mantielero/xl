# Xl
Xl is pure nim library to create, read, and modify open XML spreadsheet (Excel) files.

[![test](https://github.com/mantielero/xl/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/mantielero/xl/actions/workflows/test.yml?query=branch%3Amain)

## Features
- Pure nim, only dependency is [zippy](https://github.com/guzba/zippy "zippy") (pure nim too).
- Support .xlsx and .xltx. format.
- Read and write string, number, date, formula, hyperlink, rich string, and styles of cells, ranges, and collections.
- Move range, copy range, merge/unmerge range, insert rows, insert columns, delete rows, delete columns.
- Row height and style, column width and style.
- All styles are supported (number format, font, fill, border, alignment, and protection).

## Examples
A hello world program:
```nim
import xl

var workbook = newWorkbook()
var sheet = workbook.add("Hello World")

sheet.cell("A1").value = "English:"
sheet.cell(0, 1).value = "Hello"

workbook.save("hello_world.xlsx")
```

Load, modify, and write back to xlsx:
```nim
import std/options
import xl

var workbook = xl.load("filename.xlsx")
var sheet = workbook.active

# Read the value of a cell.
echo sheet.cell("A1").value

# Modify style and value. Style fields are `Option`s.
sheet.cell("A1").value = "Hello"
sheet.cell("A1").font = XlFont(size: some(14.0), bold: some(true))

# Read the style of a cell; the output is a valid Nim object construction.
echo sheet.cell("A1").style # all style: number format, font, fill, etc.
echo sheet.cell("A1").font  # font style only

assert $sheet.cell("A1").font == """XlFont(size: 14.0, bold: true)"""

# Reset to the default style.
sheet.cell("A2").style = default(XlStyle)

# After modifying, save to another file.
workbook.save("another.xlsx")
```

More examples: https://github.com/khchen/xl/tree/main/examples.

## Performance

Not bad....

Create or load workbook with `experimental=true` or use [cells](https://khchen.github.io/xl/#cells.i%2CXlWorkbook%2Cint "cells") iterator for workbook to get best performance.

The following code can parse [large.xlsx](https://github.com/theorchard/openpyxl/blob/master/openpyxl/benchmarks/files/large.xlsx "large.xlsx") less than 5 seconds on my computer.

```nim
import xl

var workbook = xl.load("large.xlsx", experimental=true)
var total = 0.0

for cell in workbook.cells("Sheet1"):
  if cell.isNumber:
    total += cell.number
```

```
# Nim Compiler Version 1.6.8
nim r -d:release -d:danger --opt:speed -d:lto --gc:arc large.nim
```

## Docs
* `docs/xl.html` — API reference generated from the source doc comments.
  Regenerate it with `nimble docs`. GitHub Pages serves this directory
  (`docs/index.html` redirects to `xl.html`).
* `docs/theindex.html` — alphabetical symbol index.
* `docs/COMPAT.md` — feature matrix (read / write / preserve on save) with
  executable examples.
* `docs/DECISIONS.md` — design decisions and discarded alternatives.
* Streaming reader: `xl/reader` (`openReader`, `sheet.rows`).
* Streaming writer: `xl/writer` (`openStreamingWriter`, `writeRow`, `close`).
* Formula parser: `xl/formula/parser` (`tokenizeFormula`, `parseFormula`).
* Formula evaluation lives in the separate `xl_calc` package (see
  `xl_calc/readme.md`).

## Package layout
The package follows the standard Nimble layout: `xl.nimble` declares
`srcDir = "src"`, the public entry point is `src/xl.nim`, and public submodules
live under `src/xl/`. Tests are in `tests/`, examples in `examples/` and
benchmarks in `bench/`.

## License
Read license.txt for more details.

Copyright (c) Chen Kai-Hung, Ward. All rights reserved.
