## Unit tests for the v2 facade, phase 4 block 4: structural edits.

import std/[os, strutils]
import ../../src/xlsx/core/value
import ../../src/xlsx/book/bookapi
import ../../src/xlsx/zipio

block: # insertRows shifts cells and rewrites formulas
  var wb = newWorkbook()
  let ws = wb.active
  ws["A1"] = "a"
  ws["A2"] = "b"
  ws["A3"] = "c"
  ws["B1"].formula = "A2&\"!\""
  ws["B4"].formula = "SUM(A1:A3)"
  ws.insertRows(2, 1)
  doAssert ws["A1"].value.asString == "a"
  doAssert ws["A3"].value.asString == "b"
  doAssert ws["A4"].value.asString == "c"
  doAssert ws["B1"].formula == "A3&\"!\""
  doAssert ws["B5"].formula == "SUM(A1:A4)"

block: # deleteRows removes the span and shifts cells up
  var wb = newWorkbook()
  let ws = wb.active
  for i in 1 .. 4:
    ws["A" & $i] = "r" & $i
  ws.deleteRows(2, 2)
  doAssert ws["A1"].value.asString == "r1"
  doAssert ws["A2"].value.asString == "r4"
  doAssert ws["A3"].value.asString == ""

block: # deleting a referenced row yields #REF!
  var wb = newWorkbook()
  let ws = wb.active
  ws["A1"] = 10
  ws["A2"] = 20
  ws["B1"].formula = "A2*2"
  ws.deleteRows(2, 1)
  doAssert ws["B1"].formula == "#REF!*2"

block: # inserting and deleting columns
  var wb = newWorkbook()
  let ws = wb.active
  ws["A1"] = "a"
  ws["B1"] = "b"
  ws["C1"] = "c"
  ws.insertCols(2, 1)       # insert before B
  doAssert ws["A1"].value.asString == "a"
  doAssert ws["B1"].value.asString == ""
  doAssert ws["C1"].value.asString == "b"
  ws.deleteCols(2, 1)       # remove the inserted column
  doAssert ws["B1"].value.asString == "b"
  doAssert ws["C1"].value.asString == "c"

block: # merged ranges move with inserted rows
  var wb = newWorkbook()
  let ws = wb.active
  ws["A1"] = "x"
  ws.range("A5:C5").merge()
  ws.insertRows(1, 2)
  # The merge moved from A5:C5 to A7:C7.
  let path = getTempDir() / "xl-edit-merge.xlsx"
  wb.save(path)
  wb.close()
  let z = openZip(path)
  let xml = z.readEntry("xl/worksheets/sheet1.xml")
  z.close()
  doAssert "<mergeCell ref=\"A7:C7\"/>" in xml
  removeFile(path)

block: # edits survive a save/open round-trip
  let path = getTempDir() / "xl-edit-rt.xlsx"
  var wb = newWorkbook()
  let ws = wb.active
  ws["A1"] = 1
  ws["A2"] = 2
  ws["A3"].formula = "SUM(A1:A2)"
  ws.insertRows(1, 1)              # shift everything down one
  wb.save(path)
  wb.close()
  var wb2 = openWorkbook(path)
  doAssert wb2.active["A4"].formula == "SUM(A2:A3)"
  wb2.close()
  removeFile(path)

echo "tbookedit: ok"

block: # merges parsed from an opened file move with a structural edit
  let src = "tests/fixtures/openpyxl/sample.xlsx"
  let path = getTempDir() / "xl-edit-opened-merge.xlsx"
  copyFile(src, path)
  var wb = openWorkbook(path)
  wb.active.insertRows(1, 1)          # one row at the top
  wb.save()
  wb.close()
  let z = openZip(path)
  let xml = z.readEntry("xl/worksheets/sheet1.xml")
  z.close()
  doAssert "ref=\"D90:H90\"" in xml       # D89:H89 shifted down
  doAssert "ref=\"D89:H89\"" notin xml
  doAssert xml.count("<mergeCells") == 1  # no duplicate block
  removeFile(path)
