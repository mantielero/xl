## Unit tests for the v2 facade, phase 4 block 2: formulas and dates.

import std/[os, strutils, times]
import ../../src/xlsx/core/value
import ../../src/xlsx/book/bookapi
import ../../src/xlsx/zipio

proc sheetXml(path: string): string =
  let z = openZip(path)
  try: z.readEntry("xl/worksheets/sheet1.xml")
  finally: z.close()

proc stylesXml(path: string): string =
  let z = openZip(path)
  try: z.readEntry("xl/styles.xml")
  finally: z.close()

block: # plain formula by cell and range, with '=' stripped
  var wb = newWorkbook()
  let ws = wb.active
  ws["A1"] = 10
  ws["A2"] = 20
  ws["B1"].formula = "=SUM(A1:A2)"
  doAssert ws["B1"].formula == "SUM(A1:A2)"
  ws.range("C1:C2").formula = "A1*2"
  doAssert ws["C1"].formula == "A1*2"
  doAssert ws["C2"].formula == "A1*2"

block: # future functions are qualified with _xlfn automatically
  var wb = newWorkbook()
  let ws = wb.active
  ws["A1"].formula = "XLOOKUP(1,A:A,B:B)"
  doAssert ws["A1"].formula == "_xlfn.XLOOKUP(1,A:A,B:B)"

block: # array formula emits t="array" ref=
  let path = getTempDir() / "xl-f-array.xlsx"
  var wb = newWorkbook()
  wb.active["A1"].arrayFormula("SUM(B1:B3)", "A1:A3")
  wb.save(path)
  wb.close()
  let xml = sheetXml(path)
  doAssert "<f t=\"array\" ref=\"A1:A3\">SUM(B1:B3)</f>" in xml
  removeFile(path)

block: # dynamic-array formula emits cm="1"
  let path = getTempDir() / "xl-f-dyn.xlsx"
  var wb = newWorkbook()
  wb.active["B1"].dynamicFormula("UNIQUE(A1:A3)", "B1")
  wb.save(path)
  wb.close()
  let xml = sheetXml(path)
  doAssert "cm=\"1\"" in xml
  doAssert "_xlfn.UNIQUE(A1:A3)" in xml
  removeFile(path)

block: # dates write a serial value and a date number format
  let path = getTempDir() / "xl-f-date.xlsx"
  var wb = newWorkbook()
  wb.active["A1"] = dateTime(2024, mMar, 15, 0, 0, 0, zone = utc())
  wb.save(path)
  wb.close()
  let sheet = sheetXml(path)
  # Serial for 2024-03-15 in the 1900 system is 45366.
  doAssert "<v>45366</v>" in sheet
  doAssert "s=\"" in sheet
  let styles = stylesXml(path)
  doAssert "m/d/yyyy" in styles or "yyyy" in styles
  removeFile(path)

block: # formula cells survive a save/open round-trip
  let path = getTempDir() / "xl-f-rt.xlsx"
  var wb = newWorkbook()
  let ws = wb.active
  ws["A1"] = 1
  ws["A2"] = 2
  ws["A3"].formula = "SUM(A1:A2)"
  wb.save(path)
  wb.close()

  var wb2 = openWorkbook(path)
  doAssert wb2.active["A3"].formula == "SUM(A1:A2)"
  doAssert wb2.active["A1"].value.asFloat == 1
  wb2.close()
  removeFile(path)

echo "tbookformulas: ok"
