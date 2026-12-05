## Write one configurable dataset with the v2 editor.

import std/[cmdline, strutils]
import ../../src/xlsx/book/bookapi

const Cols = 10

proc main() =
  if paramCount() notIn {2, 3}:
    raise newException(ValueError,
      "usage: bench_write_xl numbers|strings|dates FILE.xlsx [ROWS]")
  let
    kind = paramStr(1)
    path = paramStr(2)
    rows = if paramCount() == 3: parseInt(paramStr(3)) else: 1_000_000

  var workbook = newWorkbook("Sheet1")
  let sheet = workbook.active

  case kind
  of "numbers":
    for row in 1 .. rows:
      for col in 1 .. Cols:
        sheet[row, col] = row * Cols + col
  of "strings":
    for row in 1 .. rows:
      for col in 1 .. Cols:
        sheet[row, col] = "value-" & $row & "-" & $col
  of "dates":
    for row in 1 .. rows:
      for col in 1 .. Cols:
        sheet[row, col] = 40000.0 + row.float + col.float / Cols.float
  else:
    raise newException(ValueError, "unknown dataset: " & kind)

  workbook.save(path)
  workbook.close()

main()
