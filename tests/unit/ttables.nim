## Unit tests for Phase 5.4a typed table reading.
##
## The streaming reader resolves worksheet table relationships and exposes the
## small `tableN.xml` parts as typed records without loading `sheetData`.
## A legacy edit must leave the table part, its relationship and its content
## type untouched.

import std/[os, strutils]
import ../../xl
import ../../src/xl/opc
import ../../src/xl/xmlio/spandom
import ../../src/xl/zipio
import ../../tools/xmlcmp

const TableFixture = "tests/fixtures/rust_xlsxwriter/table01.xlsx"

proc repoRoot(): string =
  result = currentSourcePath().splitPath.head / ".." / ".."
  normalizePath(result)

proc tempPath(name: string): string =
  getTempDir() / "xl-tables-" & name & ".xlsx"

proc partText(path, part: string): string =
  let zip = openZip(path)
  defer: zip.close()
  zip.readEntry(part)

proc childFragment(path, part, name: string): string =
  let doc = parseSpandom(partText(path, part))
  let node = doc.root.findChild(name)
  if node == nil: "" else: doc.serializeNode(node)

proc hasTableRelationship(path: string): bool =
  let pkg = openPackage(path)
  defer: pkg.close()
  for rel in pkg.relationships("xl/worksheets/sheet1.xml"):
    if rel.mode == tmInternal and rel.kind.endsWith("/table") and
       rel.target == "xl/tables/table1.xml":
      return true

proc tableContentType(path: string): string =
  let pkg = openPackage(path)
  defer: pkg.close()
  pkg.part("xl/tables/table1.xml").contentType

proc expectReadError(body: proc()) =
  try:
    body()
    doAssert false, "expected XlXmlFormatError"
  except XlXmlFormatError:
    discard

proc testFixtureRead(root: string) =
  let reader = openReader(root / TableFixture)
  try:
    let sheet = reader.sheet(0)
    doAssert sheet.tables.len == 1
    let table = sheet.tables[0]
    doAssert table.partName == "xl/tables/table1.xml"
    doAssert table.id == 1
    doAssert table.name == "Table1"
    doAssert table.displayName == "Table1"
    doAssert table.reference == "C3:F13"
    doAssert table.autoFilterRef == "C3:F13"
    doAssert not table.totalsRowShown
    doAssert not table.hasExtensions
    doAssert table.columns.len == 4
    for i, column in table.columns:
      doAssert column.id == i + 1
      doAssert column.name == "Column" & $(i + 1)
      doAssert column.totalsRowFunction == ""
      doAssert column.totalsRowLabel == ""
    doAssert table.styleInfo.name == "TableStyleMedium9"
    doAssert table.styleInfo.showRowStripes
    doAssert not table.styleInfo.showFirstColumn
    doAssert not table.styleInfo.showLastColumn
    doAssert not table.styleInfo.showColumnStripes

    var headers: seq[string] = @[]
    for row in sheet.rows:
      for column in 2 .. 5:
        let cell = row.cell(column)
        if cell.kind != sctEmpty:
          headers.add cell.value
    doAssert headers == @["Column1", "Column2", "Column3", "Column4"]
  finally:
    reader.close()

proc testMetadataOption(root: string) =
  let reader = openReader(root / TableFixture,
    XlReaderOptions(readSheetMetadata: false))
  try:
    doAssert reader.sheet(0).tables.len == 0
  finally:
    reader.close()

proc testLegacyPreservation(root: string) =
  let source = root / TableFixture
  let tableBefore = partText(source, "xl/tables/table1.xml")
  let partsBefore = childFragment(source, "xl/worksheets/sheet1.xml",
                                  "tableParts")
  doAssert hasTableRelationship(source)
  let path = tempPath("legacy")
  var workbook = xl.load(source)
  workbook.sheet(0).cell("C3").value = "changed"
  workbook.save(path)

  doAssert partText(path, "xl/tables/table1.xml") == tableBefore
  doAssert sameXml(parseXmlString(partsBefore),
                   parseXmlString(childFragment(path,
                     "xl/worksheets/sheet1.xml", "tableParts")))
  doAssert hasTableRelationship(path)
  doAssert tableContentType(path) == tableContentType(source)

  let loaded = openReader(path)
  try:
    let table = loaded.sheet(0).tables[0]
    doAssert table.reference == "C3:F13"
    doAssert table.columns[0].name == "Column1"
  finally:
    loaded.close()
  removeFile(path)

proc testMalformedTable(root: string) =
  let source = root / TableFixture
  let path = tempPath("malformed")
  let pkg = openPackage(source)
  pkg.markDirty("xl/tables/table1.xml",
    "<table xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"" &
    " id=\"not-a-number\" name=\"Table1\" displayName=\"Table1\"" &
    " ref=\"C3:F13\"/>")
  pkg.save(path)
  pkg.close()
  expectReadError(proc() =
    let reader = openReader(path)
    defer: reader.close()
    discard reader.sheet(0).tables.len)
  removeFile(path)

when isMainModule:
  let root = repoRoot()
  testFixtureRead(root)
  testMetadataOption(root)
  testLegacyPreservation(root)
  testMalformedTable(root)
  echo "tests/unit/ttables.nim: OK"
