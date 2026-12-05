## Unit tests for the v2 facade, phase 4 block 1: styles.

import std/[os, strutils]
import ../../src/xlsx/core/value
import ../../src/xlsx/core/errors
import ../../src/xlsx/book/bookapi
import ../../src/xlsx/zipio

proc part(path, name: string): string =
  let z = openZip(path)
  try:
    z.readEntry(name)
  finally:
    z.close()

block: # style builder produces fonts/fills/numFmts
  let bold = style(bold = true)
  doAssert bold.rawFontBold
  let withSize = style(bold = true, size = 14.0)
  doAssert withSize.rawFontSize == 14.0

block: # combining styles overrides fields
  let base = style(bold = true, fill = "#FFFFFF")
  let combined = base + style(numFmt = "0.00")
  doAssert combined.rawFontBold
  doAssert combined.rawNumFmt == "0.00"
  doAssert combined.rawFill == "#FFFFFF"

block: # applying a style writes styles.xml and s=" on cells
  let path = getTempDir() / "xl-styles-apply.xlsx"
  var wb = newWorkbook()
  let ws = wb.active
  ws.append("Name", "Score")
  let head = style(bold = true, fill = "#DDDDDD")
  ws.range("A1:B1").style = head
  wb.save(path)
  wb.close()

  let styles = part(path, "xl/styles.xml")
  doAssert "<font><b/></font>" in styles
  doAssert "patternType=\"solid\"" in styles
  doAssert "fgColor rgb=\"#DDDDDD\"" in styles
  let sheet = part(path, "xl/worksheets/sheet1.xml")
  doAssert "s=\"1\"" in sheet or "s=\"2\"" in sheet
  removeFile(path)

block: # a styled empty cell keeps its s= reference
  let path = getTempDir() / "xl-styles-empty.xlsx"
  var wb = newWorkbook()
  wb.active["C3"].style = style(numFmt = "0.00")
  wb.save(path)
  wb.close()
  let sheet = part(path, "xl/worksheets/sheet1.xml")
  doAssert "<c r=\"C3\" s=\"" in sheet
  removeFile(path)

block: # styling an opened workbook appends records (no error)
  let path = getTempDir() / "xl-styles-opened.xlsx"
  var wb = newWorkbook()
  wb.active["A1"] = 1
  wb.save(path)
  wb.close()

  var wb2 = openWorkbook(path)
  wb2.active["A1"].style = style(bold = true)
  wb2.save()
  wb2.close()

  let styles = part(path, "xl/styles.xml")
  doAssert "<font><b/></font>" in styles
  removeFile(path)

echo "tbookstyles: ok"
