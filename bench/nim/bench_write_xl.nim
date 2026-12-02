## Write one configurable dataset with the baseline xl library.

import std/[cmdline, strutils]
import ../../src/xl

const Cols = 10

proc main() =
  if paramCount() notIn {2, 3}:
    raise newException(ValueError,
      "usage: bench_write_xl numbers|strings|dates FILE.xlsx [ROWS]")
  let
    kind = paramStr(1)
    path = paramStr(2)
    rows = if paramCount() == 3: parseInt(paramStr(3)) else: 1_000_000

  var workbook = newWorkbook()
  var sheet = workbook.add("Sheet1")

  case kind
  of "numbers":
    for row in 0 ..< rows:
      for col in 0 ..< Cols:
        sheet.cell(row, col).value = row * Cols + col
  of "strings":
    for row in 0 ..< rows:
      for col in 0 ..< Cols:
        sheet.cell(row, col).value = "value-" & $row & "-" & $col
  of "dates":
    # The baseline has no constant-memory date writer. Serials exercise the
    # same numeric path used by date cells and keep this benchmark comparable.
    for row in 0 ..< rows:
      for col in 0 ..< Cols:
        sheet.cell(row, col).value = 40000.0 + row.float + col.float / Cols.float
  else:
    raise newException(ValueError, "unknown dataset: " & kind)

  workbook.save(path)

main()
