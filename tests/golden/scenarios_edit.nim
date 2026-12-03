## Golden scenario: structural edits (insert/delete) and formulas that follow.

import ../../src/xl
import ./support

proc build(): XlWorkbook =
  result = newWorkbook()
  let ws = result.add("Edit")
  ws["A1"].value = "a"
  ws["A2"].value = "b"
  ws["A3"].value = "c"
  ws["B1"].formula = "A2&\"!\""
  ws["B4"].formula = "SUM(A1:A3)"
  ws.insertRow(1, 1)              # insert a row before row 2
  ws.deleteCol(3, 1)              # delete an empty column to the right
  ws["D1"].value = "z"

when isMainModule:
  reportGolden("edit", snapshot(build()))
  echo "scenarios_edit: ok"
