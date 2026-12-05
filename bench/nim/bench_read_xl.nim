## Read every cell of a workbook with the v2 editor.

import std/[cmdline, math, strutils]
import ../../src/xlsx/book/bookapi
import ../../src/xlsx/core/value

proc main() =
  if paramCount() != 1:
    raise newException(ValueError, "usage: bench_read_xl FILE.xlsx")

  let workbook = openWorkbook(paramStr(1))
  var
    count: int64 = 0
    numberSum = 0.0
    textLength: int64 = 0
    errors = 0

  let sheet = workbook.active
  let (maxRow, maxCol) = sheet.usedBounds
  for row in 1 .. maxRow:
    for col in 1 .. maxCol:
      let v = sheet[row, col].value
      if v.isEmpty:
        continue
      inc count
      if v.isNumber:
        numberSum += v.asFloat
      else:
        textLength += v.asString.len

  workbook.close()
  echo "count=", count, " number_sum=", numberSum.formatFloat(ffDecimal, 6),
    " text_length=", textLength, " errors=", errors

main()
