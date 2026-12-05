# Migrating from v1 to v2

`xlsx` (formerly `xl`) 2.0.0 replaces the original DOM-based editor (`xl/legacy`, types
`XlWorkbook`/`XlSheet`/`XlCell`, `newWorkbook()`/`load`/`save`) with an
ergonomic façade in `xlsx/book/bookapi`. This guide maps the common calls.

The last release with the v1 API is tagged **`v1-legacy-final`**. No
compatibility shim ships in 2.0.0 (decision D2 in `docs/DECISIONS.md`); the two
APIs never need to be mixed in one program.

## The mental model

| v1 (`xl/legacy`) | v2 (`xlsx/book/bookapi`) |
|---|---|
| `newWorkbook()` then `workbook.add("Name")` | `newWorkbook("Name")` (first sheet) or `wb.addSheet("Name")` |
| `xl.load(path)` | `openWorkbook(path)` |
| `workbook.save(path)` | `wb.save(path)` (then `wb.close()`) |
| `XlWorkbook`, `XlSheet`, `XlCell` | `Workbook`, `Sheet`, `Cell` |
| rows/cols are **0-based** in `sheet[row, col]` | rows/cols are **1-based**, like A1 |
| `sheet.cell("A1").value = v` | `sheet["A1"] = v` |
| `sheet["A1"].font = XlFont(...)` | `sheet["A1"].style = style(bold = true, ...)` |

Everything indices-related is **1-based** in v2: `wb[1]` is the first sheet,
`ws[3, 2]` is `B3`, `ws.row(1)` is the first row, `col(1)` is column A.

## Creating and saving

```nim
# v1
import xlsx
var wb = newWorkbook()
var ws = wb.add("Sheet1")
ws.cell("A1").value = "Hello"
wb.save("out.xlsx")

# v2
import xlsx/book/bookapi
var wb = newWorkbook("Sheet1")
let ws = wb.active
ws["A1"] = "Hello"
wb.save("out.xlsx")
wb.close()
```

## Reading and editing

```nim
# v1
var wb = xl.load("in.xlsx")
let value = wb.sheet("Data").cell("A1").value
wb.active["B2"].value = 42
wb.save("in.xlsx")

# v2
var wb = openWorkbook("in.xlsx")
let value = wb["Data"]["A1"].value.asString
wb.active["B2"] = 42
wb.save()          # saves back to the opened path, atomically
wb.close()
```

`Value` exposes `asString`, `asFloat`, `asInt`, `asBool`, `asDateTime`
(`Option[DateTime]`), and `isNumber`/`isText`/`isEmpty`/`isDate`/…

## Styles

```nim
# v1 — mutate individual Option fields
sheet["A1"].font = XlFont(bold: some(true), size: some(14.0))
sheet["A1"].fill = XlFill(patternFill: some(XlPattern(...)))

# v2 — immutable Style values built and combined
sheet["A1"].style = style(bold = true, size = 14.0, fill = "#DDDDDD")
sheet["A1"].style = style(bold = true) + style(numFmt = "0.00")   # `+` overrides

# full fidelity when the builder is not enough
import xlsx/core/style
sheet["A1"].style = Style(raw: XlStyle(
  font: XlFont(bold: some(true), color: some(XlColor(rgb: some("FF0000"))))))
```

Styling works on both created and opened workbooks: new records are appended to
the file's own `styles.xml`, keeping existing styles intact.

## Formulas

```nim
# v1
sheet["B1"].formula = "SUM(A1:A2)"

# v2 — the leading "=" is optional; Excel 2010+ names are _xlfn-qualified
sheet["B1"].formula = "SUM(A1:A2)"
sheet["B2"].formula = "XLOOKUP(A1,A:A,B:B)"          # stored as _xlfn.XLOOKUP(...)
sheet["B3"].arrayFormula("SUM(A1:A2)", "B3:B4")      # legacy CSE array formula
sheet["B4"].dynamicFormula("UNIQUE(A1:A2)", "B4")    # dynamic array (cm="1")
```

## Structural edits

```nim
# v1 — 0-based `at`
ws.insertRow(0, 2)
ws.deleteCol(3)

# v2 — 1-based `at`; formulas, merges, validations, CF and table ranges follow
ws.insertRows(1, 2)
ws.deleteCols(4)
```

## Row/column presentation, merges, freeze

```nim
# v1
sheet.col(0).width = 20
sheet.row(0).height = 30
sheet.row(0).hidden = true
sheet{"A1:B2"}.merge()

# v2
sheet.col("A").width = 20            # or sheet.col(1)
sheet.row(1).height = 30
sheet.row(1).hidden = true
sheet.range("A1:B2").merge()
```

## Protection, properties

```nim
# v1
ws.protect(password = some("pw"))
wb.properties = XlProperties(title: "Report")

# v2
ws.protectSheet(password = "pw")
wb.setTitle("Report")
wb.addCustomProperty("Department", "Finance")
```

## Streaming API (unchanged)

The streaming reader (`xlsx/reader`) and constant-memory writer (`xlsx/writer`)
keep their v1 surface. If code only streams, it needs no changes; you may still
narrow `import xlsx` to `import xlsx/reader` / `import xlsx/writer`.

## Errors

v1 raised `XlError`. v2 keeps `XlError` as the base and adds specific subtypes
(`XlFormatError`, `XlLimitError`, `XlPasswordError`, `XlIoError`) from
`xlsx/core/errors`; catching `XlError` still works.

## Checklist

- Replace `xl.load` → `openWorkbook`; `newWorkbook()` + `add` → `newWorkbook(name)` + `addSheet`.
- Add 1 to every row/column index (`sheet[row, col]`, `insertRow`, `deleteRow`,
  `insertCol`, `deleteCol`, `col(...)`, `row(...)`).
- `sheet.cell("A1").value = v` → `sheet["A1"] = v`; reads gain `.asString`/…
- Mutating style fields → build a `Style` with `style(...)` / `Style(raw: ...)`.
- `sheet{...}` range sugar → `sheet.range("A1:B2")`.
- Call `wb.close()` when finished with an opened workbook.
