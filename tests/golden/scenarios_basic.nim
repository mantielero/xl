## Golden scenario: basic values, formulas, merges and a second sheet.
##
## Builds a workbook with the legacy editor and records a normalized snapshot.
## Used as a behavioural oracle for the v2 editor (PLAN-V2, section 4.2).

import std/[times]
import ../../src/xl
import ./support

proc build(): XlWorkbook =
  result = newWorkbook()
  let ws = result.add("Data")
  ws["A1"].value = "Product"
  ws["B1"].value = "Qty"
  ws["C1"].value = 3.5
  ws["A2"].value = "Ada"
  ws["B2"].value = 10
  ws["A3"].value = "Grace"
  ws["B3"].value = 20
  ws["B4"].formula = "SUM(B2:B3)"
  ws["A5"].value = "TRUE"
  ws["A6"].value = dateTime(2024, mMar, 15, 0, 0, 0, zone = utc())
  ws.range("A8:C8").merge()

  let second = result.add("Other")
  second["A1"].value = "x"
  second["A1"].formula = "Data!B2*2"

when isMainModule:
  reportGolden("basic", snapshot(build()))
  echo "scenarios_basic: ok"
