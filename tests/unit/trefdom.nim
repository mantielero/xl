## Integration tests for Phase 7.1c: structural edits rewrite the reference
## ranges stored in the worksheet and workbook DOM (data validations,
## conditional formatting, tables, drawings and defined names).

import std/[os, strutils]
import ../../src/xlsx/book/bookapi
import ../../src/xlsx/zipio

proc repoRoot(): string =
  result = currentSourcePath().splitPath.head / ".." / ".."
  normalizePath(result)

proc copyFixture(relative, suffix: string): string =
  result = getTempDir() / ("xl-refdom-" & suffix & ".xlsx")
  copyFile(repoRoot() / relative, result)

proc readPart(path, part: string): string =
  let archive = openZip(path)
  try:
    result = archive.readEntry(part)
  finally:
    archive.close()

block: # data validation sqref and list formula are rewritten
  let path = copyFixture("tests/fixtures/libxlsxwriter/data_validation01.xlsx",
                         "dv")
  var wb = openWorkbook(path)
  wb["Sheet1"].insertCols(3, 1)   # insert a column before C -> validation moves
  wb.save()
  wb.close()

  let xml = readPart(path, "xl/worksheets/sheet1.xml")
  doAssert "sqref=\"D2\"" in xml
  doAssert "sqref=\"C2\"" notin xml
  removeFile(path)

block: # conditional-formatting sqref and formula ranges are rewritten
  let path = copyFixture("tests/fixtures/openpyxl/conditional_formatting.xlsx",
                         "cf")
  var wb = openWorkbook(path)
  wb["Sheet1"].insertRows(1, 2)   # insert two rows at the top
  wb.save()
  wb.close()

  let xml = readPart(path, "xl/worksheets/sheet1.xml")
  doAssert "sqref=\"B3:B12\"" in xml
  doAssert "sqref=\"A3:A1048576\"" in xml
  doAssert "sqref=\"B1:B10\"" notin xml
  doAssert "A3:A1048578" notin xml
  removeFile(path)

block: # defined-name ranges pointing at the edited sheet are rewritten
  let path = copyFixture("tests/fixtures/openpyxl/hidden_sheets.xlsx", "dn")
  var wb = openWorkbook(path)
  wb["Sheet"].insertCols(1, 1)    # insert a column before A
  wb.save()
  wb.close()

  let xml = readPart(path, "xl/workbook.xml")
  doAssert "Sheet!$B$1:$E$5" in xml
  doAssert "Sheet!$C$9:$G$14" in xml
  doAssert "Sheet!$1:$1" in xml
  removeFile(path)

block: # table part ref and autoFilter range are rewritten
  let path = copyFixture("tests/fixtures/rust_xlsxwriter/table01.xlsx", "tbl")
  var wb = openWorkbook(path)
  wb["Sheet1"].insertRows(1, 2)   # table C3:F13 -> C5:F15
  wb.save()
  wb.close()

  let xml = readPart(path, "xl/tables/table1.xml")
  doAssert "ref=\"C5:F15\"" in xml
  doAssert "ref=\"C3:F13\"" notin xml
  removeFile(path)

block: # table part is preserved untouched when nothing shifts
  let path = copyFixture("tests/fixtures/rust_xlsxwriter/table01.xlsx", "tbl2")
  let before = readPart(path, "xl/tables/table1.xml")
  var wb = openWorkbook(path)
  wb["Sheet1"].insertCols(9, 1)   # shift a column far right of the table
  wb.save()
  wb.close()
  let after = readPart(path, "xl/tables/table1.xml")
  doAssert after == before
  removeFile(path)

block: # drawing anchors shift with inserted rows and columns
  let path = copyFixture("tests/fixtures/libxlsxwriter/image04.xlsx", "drw")
  var wb = openWorkbook(path)
  let ws = wb["Sheet1"]
  ws.insertRows(1, 2)             # from row 8 -> 10, to row 9 -> 11
  ws.insertCols(1, 1)             # from/to col 4 -> 5
  wb.save()
  wb.close()

  let xml = readPart(path, "xl/drawings/drawing1.xml")
  doAssert "<xdr:row>10</xdr:row>" in xml
  doAssert "<xdr:row>11</xdr:row>" in xml
  doAssert "<xdr:col>5</xdr:col>" in xml
  doAssert "<xdr:row>8</xdr:row>" notin xml
  removeFile(path)

block: # drawing part is preserved untouched when nothing shifts
  let path = copyFixture("tests/fixtures/libxlsxwriter/image04.xlsx", "drw2")
  let before = readPart(path, "xl/drawings/drawing1.xml")
  var wb = openWorkbook(path)
  wb["Sheet1"].insertCols(21, 1)  # far right of the anchor
  wb.save()
  wb.close()
  let after = readPart(path, "xl/drawings/drawing1.xml")
  doAssert after == before
  removeFile(path)

echo "trefdom: ok"
