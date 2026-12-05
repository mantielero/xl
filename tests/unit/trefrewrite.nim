## Integration tests for Phase 7.1b formula rewriting on structural edits.
##
## `insertRows`/`deleteRows`/`insertCols`/`deleteCols` shift cell formulas that
## belong to the edited sheet and turn references to deleted cells into
## `#REF!`. Ranges stored in the worksheet DOM are out of scope here.

import std/os
import ../../src/xlsx/core/errors
import ../../src/xlsx/book/bookapi

proc openSheet(): Sheet =
  let wb = newWorkbook()
  result = wb.active

block: # row insert shifts formulas
  let xs = openSheet()
  xs["A1"].formula = "A4+A5"
  xs["B2"].formula = "SUM(A1:A5)"
  xs.insertRows(4, 2)
  doAssert xs["A1"].formula == "A6+A7"
  doAssert xs["B2"].formula == "SUM(A1:A7)"

block: # row delete shifts formulas and yields #REF!
  let xs = openSheet()
  xs["A1"].formula = "A3+A6"
  xs["B1"].formula = "A4"
  xs.deleteRows(4, 2)
  doAssert xs["A1"].formula == "A3+A4"
  doAssert xs["B1"].formula == "#REF!"

block: # column insert and delete
  let xs = openSheet()
  xs["A1"].formula = "C1:E5"
  xs.insertCols(3, 1)
  doAssert xs["A1"].formula == "D1:F5"
  xs.deleteCols(3, 1)
  doAssert xs["A1"].formula == "C1:E5"

block: # other-sheet references stay put
  var wb = newWorkbook()
  let xs = wb.active
  discard wb.addSheet("Sheet2")
  xs["A1"].formula = "Sheet2!A4+A4"
  xs.insertRows(4, 1)
  doAssert xs["A1"].formula == "Sheet2!A4+A5"

block: # formula cells move with their values
  let xs = openSheet()
  xs["A4"].formula = "B4*2"
  xs.insertRows(4, 1)
  doAssert xs["A5"].formula == "B5*2"
  doAssert xs["A4"].formula == ""

block: # formulas survive a save/load round-trip after edits
  let
    dir = getTempDir() / "xl-refrewrite-test"
  createDir(dir)
  let path = dir / "book.xlsx"
  var wb = newWorkbook()
  let ws = wb.active
  ws["A1"].formula = "B2+B3"
  ws.insertRows(2, 1)
  wb.save(path)
  wb.close()

  let wb2 = openWorkbook(path)
  doAssert wb2["Sheet1"]["A1"].formula == "B3+B4"
  wb2.close()
  removeDir(dir)

echo "trefrewrite: ok"
