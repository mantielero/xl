## Unit tests for the v2 facade, phase 3b: append, merge, freeze, column widths.

import std/[os, strutils]
import ../../src/xlsx/core/value
import ../../src/xlsx/book/bookapi
import ../../src/xlsx/zipio

proc sheetXml(path: string): string =
  let z = openZip(path)
  try:
    z.readEntry("xl/worksheets/sheet1.xml")
  finally:
    z.close()

block: # append writes consecutive rows starting at row 1
  var wb = newWorkbook()
  let ws = wb.active
  ws.append("Name", "Score")
  ws.append("Ada", 42)
  doAssert ws["A1"].value.asString == "Name"
  doAssert ws["B2"].value.asFloat == 42

block: # append on a sheet with existing cells continues after the last row
  var wb = newWorkbook()
  let ws = wb.active
  ws["A5"] = "x"
  ws.append("y")
  doAssert ws["A6"].value.asString == "y"

block: # merge emits <mergeCells> after sheetData
  let path = getTempDir() / "xl-3b-merge.xlsx"
  var wb = newWorkbook()
  wb.active.append("a", "b")
  wb.active.range("A3:C3").merge()
  wb.save(path)
  wb.close()
  let xml = sheetXml(path)
  doAssert "<mergeCells count=\"1\"><mergeCell ref=\"A3:C3\"/></mergeCells>" in xml
  doAssert xml.find("</sheetData>") < xml.find("<mergeCells")
  removeFile(path)

block: # freeze emits a <sheetView><pane> before sheetData
  let path = getTempDir() / "xl-3b-freeze.xlsx"
  var wb = newWorkbook()
  wb.active.freeze(rows = 2, cols = 1)
  wb.save(path)
  wb.close()
  let xml = sheetXml(path)
  doAssert "<pane" in xml
  doAssert "ySplit=\"2\"" in xml
  doAssert "xSplit=\"1\"" in xml
  doAssert "state=\"frozen\"" in xml
  doAssert xml.find("<sheetViews>") < xml.find("<sheetData")
  removeFile(path)

block: # column width emits <cols>
  let path = getTempDir() / "xl-3b-cols.xlsx"
  var wb = newWorkbook()
  wb.active.col("B").width = 18.5
  wb.save(path)
  wb.close()
  let xml = sheetXml(path)
  doAssert "<col min=\"2\" max=\"2\" width=\"18.5\" customWidth=\"1\"/>" in xml
  doAssert xml.find("<cols>") < xml.find("<sheetData")
  removeFile(path)

block: # all fragments coexist in schema order and round-trip
  let path = getTempDir() / "xl-3b-all.xlsx"
  var wb = newWorkbook()
  let ws = wb.active
  ws.append("Name", "Score")
  ws.append("Ada", 42)
  ws.range("A4:C4").merge()
  ws.freeze(rows = 1)
  ws.col("A").width = 24.0
  wb.save(path)
  wb.close()
  let xml = sheetXml(path)
  let iViews = xml.find("<sheetViews>")
  let iCols = xml.find("<cols>")
  let iData = xml.find("<sheetData")
  let iMerge = xml.find("<mergeCells")
  doAssert iViews >= 0 and iCols >= 0 and iData >= 0 and iMerge >= 0
  doAssert iViews < iCols and iCols < iData and iData < iMerge

  var wb2 = openWorkbook(path)
  doAssert wb2["Sheet1"]["B2"].value.asFloat == 42
  wb2.close()
  removeFile(path)

echo "tbookapi3b: ok"
