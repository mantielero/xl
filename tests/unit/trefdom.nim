## Integration tests for Phase 7.1c: structural edits rewrite the reference
## ranges stored in the worksheet and workbook DOM (data validations,
## conditional formatting and defined names).

import std/[os, strutils]
import ../../xl
import ../../src/xl/zipio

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
  let wb = load(path)
  let ws = wb["Sheet1"]
  ws.insertCol(2, 1)            # insert a column before C -> validation moves
  wb.save(path)

  let xml = readPart(path, "xl/worksheets/sheet1.xml")
  doAssert "sqref=\"D2\"" in xml
  doAssert "sqref=\"C2\"" notin xml
  removeFile(path)

block: # conditional-formatting sqref and formula ranges are rewritten
  let path = copyFixture("tests/fixtures/openpyxl/conditional_formatting.xlsx",
                         "cf")
  let wb = load(path)
  let ws = wb["Sheet1"]
  ws.insertRow(0, 2)            # insert two rows at the top
  wb.save(path)

  let xml = readPart(path, "xl/worksheets/sheet1.xml")
  doAssert "sqref=\"B3:B12\"" in xml
  doAssert "sqref=\"A3:A1048576\"" in xml
  doAssert "sqref=\"B1:B10\"" notin xml
  doAssert "A3:A1048578" notin xml
  removeFile(path)

block: # defined-name ranges pointing at the edited sheet are rewritten
  let path = copyFixture("tests/fixtures/openpyxl/hidden_sheets.xlsx", "dn")
  let wb = load(path)
  let ws = wb["Sheet"]
  ws.insertCol(0, 1)            # insert a column before A
  wb.save(path)

  let xml = readPart(path, "xl/workbook.xml")
  doAssert "Sheet!$B$1:$E$5" in xml
  doAssert "Sheet!$C$9:$G$14" in xml
  doAssert "Sheet!$1:$1" in xml
  removeFile(path)

echo "trefdom: ok"
