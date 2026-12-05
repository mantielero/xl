## Golden scenario: basic values, formulas, merges and a second sheet.
##
## Builds a workbook with the v2 editor and records a normalized snapshot.

import std/[times]
import ../../src/xlsx/book/bookapi
import ./support

proc build(): Workbook =
  result = newWorkbook("Data")
  let ws = result.active
  ws["A1"] = "Product"
  ws["B1"] = "Qty"
  ws["C1"] = 3.5
  ws["A2"] = "Ada"
  ws["B2"] = 10
  ws["A3"] = "Grace"
  ws["B3"] = 20
  ws["B4"].formula = "SUM(B2:B3)"
  ws["A5"] = "TRUE"
  ws["A6"] = dateTime(2024, mMar, 15, 0, 0, 0, zone = utc())
  ws.range("A8:C8").merge()

  let second = result.addSheet("Other")
  second["A1"] = "x"
  second["A1"].formula = "Data!B2*2"

when isMainModule:
  reportGolden("basic", snapshot(build()))
  echo "scenarios_basic: ok"
