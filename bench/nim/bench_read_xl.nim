## Read every cell of a workbook with the baseline xl library.

import std/[cmdline, math, strutils]
import ../../src/xl

proc main() =
  if paramCount() != 1:
    raise newException(ValueError, "usage: bench_read_xl FILE.xlsx")

  let workbook = xl.load(paramStr(1))
  var
    count: int64 = 0
    numberSum = 0.0
    textLength: int64 = 0
    errors = 0

  for cell in workbook.cells(0):
    inc count
    if cell.isNumber:
      try:
        numberSum += parseFloat(cell.value)
      except ValueError:
        inc errors
    else:
      textLength += cell.value.len

  echo "count=", count, " number_sum=", numberSum.formatFloat(ffDecimal, 6),
    " text_length=", textLength, " errors=", errors

main()
