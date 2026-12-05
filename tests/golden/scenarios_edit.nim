## Golden scenario: structural edits (insert/delete) and formulas that follow.

import ../../src/xlsx/book/bookapi
import ./support

proc build(): Workbook =
  result = newWorkbook("Edit")
  let ws = result.active
  ws["A1"] = "a"
  ws["A2"] = "b"
  ws["A3"] = "c"
  ws["B1"].formula = "A2&\"!\""
  ws["B4"].formula = "SUM(A1:A3)"
  ws.insertRows(2, 1)             # insert a row before row 2
  ws.deleteCols(4, 1)             # delete an empty column to the right
  ws["D1"] = "z"

when isMainModule:
  reportGolden("edit", snapshot(build()))
  echo "scenarios_edit: ok"
