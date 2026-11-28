## Integration tests for Phase 2, tasks 2.1 and 2.2: the streaming row
## iterator and the three sharedStrings storage modes.
##
## The new reader is additive and must work on the whole fixture corpus, on
## values with every XML cell type and on gaps in rows and row numbers. The
## corpus smoke test also checks that Strict OOXML sheets are discovered. The
## sharedStrings test checks that memory, lazy and mmap modes decode rich text,
## entities, OOXML escapes and phonetic runs identically, and that the mmap
## temporary file is removed on close.

import std/[json, os, strutils, tempfiles, times]
import ../../src/xl/opc
import ../../src/xl/reader

const
  CraftedSheetXml = """<?xml version="1.0" encoding="UTF-8"?>
<x:worksheet xmlns:x="http://purl.oclc.org/ooxml/spreadsheetml/main">
<x:sheetData>
<x:row r="1"><x:c r="A1" t="str"><x:f>&quot;a&quot;&amp;&quot;b&quot;</x:f><x:v>a&amp;b</x:v></x:c><x:c r="C1" t="n"><x:v>2</x:v></x:c></x:row>
<x:row r="3"><x:c r="B3" t="inlineStr"><x:is><x:r><x:t>inline </x:t></x:r><x:r><x:t>rich</x:t></x:r></x:is></x:c><x:c><x:v>7</x:v></x:c></x:row>
</x:sheetData>
</x:worksheet>"""

const
  CraftedSharedStringsXml = """<?xml version="1.0" encoding="UTF-8"?>
<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="5" uniqueCount="5"><si><t>plain &amp; simple</t></si><si><r><t>rich </t></r><r><t>run</t></r></si><si><t>visible</t><rPh sb="0" eb="3"><t>PHONETIC</t></rPh></si><si><t>x_x0041_y</t></si><si><r><t>last</t></r></si></sst>"""
  CraftedSharedSheetXml = """<?xml version="1.0" encoding="UTF-8"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData><row r="1"><c r="A1" t="s"><v>0</v></c></row><row r="2"><c r="A2" t="s"><v>1</v></c></row><row r="3"><c r="A3" t="s"><v>2</v></c></row><row r="4"><c r="A4" t="s"><v>3</v></c></row><row r="5"><c r="A5" t="s"><v>4</v></c></row></sheetData></worksheet>"""
  CraftedDateStylesXml = """<?xml version="1.0" encoding="UTF-8"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><numFmts count="1"><numFmt numFmtId="165" formatCode="yyyy-mm-dd"/></numFmts><cellXfs count="5"><xf numFmtId="0"/><xf numFmtId="14"/><xf numFmtId="165"/><xf numFmtId="0"/><xf numFmtId="46"/></cellXfs></styleSheet>"""
  CraftedDateSheetXml = """<?xml version="1.0" encoding="UTF-8"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData><row r="1"><c r="A1" s="1"><v>0</v></c></row><row r="2"><c r="A2" s="2"><v>1</v></c></row><row r="3"><c r="A3" t="d"><v>2021-01-01T02:00:00+02:00</v></c></row><row r="4"><c r="A4" s="3"><v>1</v></c></row><row r="5"><c r="A5" s="4"><v>0.5</v></c></row></sheetData></worksheet>"""

proc repoRoot(): string =
  result = currentSourcePath().splitPath.head / ".." / ".."
  normalizePath(result)

proc cellKey(cell: XlStreamCell): string =
  let kind = if cell.isEmpty: "empty" else: $cell.kind
  cell.reference & ":" & kind & ":" & cell.value

proc assertRows(reader: XlReader, sheetName: string,
                expected: openArray[seq[string]]) =
  var index = 0
  for row in reader.sheet(sheetName).rows:
    doAssert index < expected.len,
      "too many rows in " & sheetName & ": " & $row.number
    var actual: seq[string] = @[]
    for cell in row.cells:
      actual.add cellKey(cell)
    doAssert actual == expected[index],
      "row " & $row.number & " of " & sheetName & ": expected " &
      $expected[index] & ", got " & $actual
    inc index
  doAssert index == expected.len,
    "expected " & $expected.len & " rows in " & sheetName & ", got " & $index

proc smokeAllFixtures(root: string) =
  let reference = parseFile(root / "tests" / "fixtures" / "reference.json")
  doAssert reference["schemaVersion"].getInt == 1
  var
    fixtures = 0
    rows = 0

  for fixture in reference["fixtures"]:
    let path = root / fixture["path"].getStr
    doAssert fileExists(path), "missing fixture: " & path
    let reader = openReader(path)
    try:
      let expectedSheets = fixture["expected"]["sheets"]
      doAssert reader.count == expectedSheets.len,
        "sheet count changed: " & path

      var names: seq[string] = @[]
      for name in reader.sheetNames:
        names.add name
      for i in 0 ..< expectedSheets.len:
        let sheet = expectedSheets[i]
        doAssert names[i] == sheet["name"].getStr,
          "sheet name changed in " & path

      for sheet in reader.sheets:
        for row in sheet.rows:
          inc rows
    finally:
      reader.close()
    inc fixtures

  doAssert fixtures == reference["fixtures"].len
  echo "tstream: opened and streamed ", fixtures, " fixtures (", rows, " rows)"

proc assertFixtureValues(root: string) =
  let datePath = root / "tests" / "fixtures" / "calamine" / "date.xlsx"
  let dateReader = openReader(datePath)
  try:
    doAssert dateReader.count == 1
    assertRows(dateReader, "Sheet1", @[
      @["A1:d:44197", "B1:n:15"],
      @["A2:d:44198", "B2:n:16"],
      @["A3:d:10.6320601851852", "B3:n:17"]
    ])
    var serialDates: seq[DateTime] = @[]
    for row in dateReader.sheet(0).rows:
      for cell in row.cells:
        if not cell.isEmpty:
          discard cell.numberValue
      let converted = row.cells[0].dateTimeValue
      serialDates.add converted
      doAssert row.cells[0].timeValue == converted.toTime
    doAssert serialDates[0] == dateTime(2021, mJan, 1, zone = utc())
    doAssert serialDates[1] == dateTime(2021, mJan, 2, zone = utc())
    doAssert serialDates[2] == dateTime(1900, mJan, 10, hour = 15,
                                        minute = 10, second = 10, zone = utc())
  finally:
    dateReader.close()

  let typesPath = root / "tests" / "fixtures" / "libxlsxwriter" / "types02.xlsx"
  let typesReader = openReader(typesPath)
  try:
    assertRows(typesReader, "Sheet1", @[
      @["A1:b:1"],
      @["A2:b:0"]
    ])
    var values: seq[bool] = @[]
    for row in typesReader.sheet(0).rows:
      values.add row.cells[0].boolValue
    doAssert values == @[true, false]
  finally:
    typesReader.close()

  let sharedPath = root / "tests" / "fixtures" / "calamine" /
    "rich_text_shared_strings.xlsx"
  let sharedReader = openReader(sharedPath)
  try:
    assertRows(sharedReader, "Feuil1", @[
      @["A1:s:test1"],
      @["A2:s:test2 other"],
      @["A3:s:test3 aaa"],
      @["A4:s:test4"]
    ])
  finally:
    sharedReader.close()

  let inlinePath = root / "tests" / "fixtures" / "closedxml" /
    "inlined_richtext.xlsx"
  let inlineReader = openReader(inlinePath)
  try:
    var rowNumber = 0
    for row in inlineReader.sheet(0).rows:
      if rowNumber == 1:
        doAssert cellKey(row.cells[0]) == "A2:n:1"
        doAssert cellKey(row.cells[1]) == "B2:inlineStr:2006"
        doAssert cellKey(row.cells[2]) == "C2:n:41642339.56"
      inc rowNumber
    doAssert rowNumber == 28
  finally:
    inlineReader.close()

  let errorsPath = root / "tests" / "fixtures" / "calamine" / "errors.xlsx"
  let errorsReader = openReader(errorsPath)
  try:
    let expected = @[
      "A1:e:#DIV/0!",
      "A2:e:#NAME?",
      "A3:e:#VALUE!",
      "A4:e:#NULL!",
      "A5:e:#REF!",
      "A6:e:#NUM!",
      "A7:e:#N/A"
    ]
    var index = 0
    for row in errorsReader.sheet(0).rows:
      if index >= expected.len:
        break
      doAssert row.cells.len == 1
      doAssert cellKey(row.cells[0]) == expected[index]
      inc index
    doAssert index == expected.len
  finally:
    errorsReader.close()

  let emptyPath = root / "tests" / "fixtures" / "calamine" / "empty_sheet.xlsx"
  let emptyReader = openReader(emptyPath)
  try:
    assertRows(emptyReader, "Sheet1", @[])
  finally:
    emptyReader.close()
  echo "tstream: every streamed cell type produced the expected value"

proc assertStrictAndGaps(root: string) =
  let path = root / "tests" / "fixtures" / "apache_poi" / "SimpleStrict.xlsx"
  let reader = openReader(path)
  try:
    doAssert reader.count == 2
    doAssert reader.sheet(1).name == "Sheet Number 2"
    assertRows(reader, "Sheet1", @[
      @["A1:s:test", "B1:empty:", "C1:n:1"],
      @["A2:s:test 2", "B2:empty:", "C2:n:2"],
      @["A3:empty:", "B3:empty:", "C3:n:3"],
      @["A4:empty:", "B4:empty:", "C4:n:4"],
      @["A5:empty:", "B5:empty:", "C5:n:5"],
      @["A6:empty:", "B6:empty:", "C6:n:6"]
    ])
    assertRows(reader, "Sheet Number 2", @[
      @["A1:s:This is sheet 2"],
      @["A2:s:Stuff"],
      @["A3:n:1", "B3:n:2", "C3:n:3", "D3:n:4", "E3:n:5", "F3:n:6"],
      @["A4:d:1990-01-01"],
      @[],
      @[],
      @["A7:n:10", "B7:empty:", "C7:n:3"]
    ])
    var rows: seq[XlStreamRow] = @[]
    for row in reader.sheet(0).rows:
      rows.add row
    doAssert rows[0].cells[1].isEmpty
    doAssert rows[0].cells[1].reference == "B1"
    doAssert rows[0].cells[1].style == -1
    doAssert rows[0].cell(1).isEmpty
    doAssert rows[0].cell("B1").isEmpty
    var secondRows: seq[XlStreamRow] = @[]
    for row in reader.sheet(1).rows:
      secondRows.add row
    doAssert secondRows[3].cells[0].dateTimeValue == dateTime(1990, mJan, 1,
                                                             zone = utc())
  finally:
    reader.close()
  echo "tstream: Strict namespaces, gaps and empty rows streamed correctly"

proc assertCraftedTypes(root: string) =
  let source = root / "tests" / "fixtures" / "calamine" / "date.xlsx"
  let target = getTempDir() / "xl-stream-crafted.xlsx"
  copyFile(source, target)

  let pkg = openPackage(target)
  try:
    pkg.markDirty("xl/worksheets/sheet1.xml", CraftedSheetXml)
    pkg.save(target)
  finally:
    pkg.close()

  let reader = openReader(target)
  try:
    assertRows(reader, "Sheet1", @[
      @["A1:str:a&b", "B1:empty:", "C1:n:2"],
      @[],
      @["A3:empty:", "B3:inlineStr:inline rich", "C3:n:7"]
    ])
    var rows: seq[XlStreamRow] = @[]
    for row in reader.sheet(0).rows:
      rows.add row
    doAssert rows[0].cells[0].formula == "\"a\"&\"b\""
    doAssert rows[2].cell(2).reference == "C3"
    doAssert not rows[2].cell(2).isEmpty
    doAssert rows[2].cell(2).numberValue == 7.0
  finally:
    reader.close()
    removeFile(target)
  echo "tstream: prefixed elements, formula strings and generated references work"

proc assertDateSystems(root: string) =
  let source = root / "tests" / "fixtures" / "calamine" / "date.xlsx"
  let (dirFile, tempDir) = createTempFile("xl-dates-", ".dir", getTempDir())
  close dirFile
  removeFile(tempDir)
  createDir(tempDir)
  let target = tempDir / "dates.xlsx"
  copyFile(source, target)

  let pkg = openPackage(target)
  try:
    let workbookXml = pkg.readPart("xl/workbook.xml").replace(
      "date1904=\"false\"", "date1904=\"1\"")
    doAssert workbookXml.contains("date1904=\"1\"")
    pkg.markDirty("xl/workbook.xml", workbookXml)
    pkg.markDirty("xl/styles.xml", CraftedDateStylesXml)
    pkg.markDirty("xl/worksheets/sheet1.xml", CraftedDateSheetXml)
    pkg.save(target)
  finally:
    pkg.close()

  let reader = openReader(target)
  try:
    var rows: seq[XlStreamRow] = @[]
    for row in reader.sheet(0).rows:
      rows.add row
    doAssert rows[0].cells[0].kind == sctDate
    doAssert rows[0].cells[0].date1904
    doAssert rows[0].cells[0].dateTimeValue == dateTime(1904, mJan, 1,
                                                        zone = utc())
    doAssert rows[1].cells[0].dateTimeValue == dateTime(1904, mJan, 2,
                                                        zone = utc())
    doAssert rows[2].cells[0].kind == sctDate
    doAssert rows[2].cells[0].dateTimeValue == dateTime(2021, mJan, 1,
                                                        zone = utc())
    doAssert rows[3].cells[0].kind == sctNumber
    doAssert rows[4].cells[0].dateTimeValue == dateTime(1904, mJan, 1,
                                                        hour = 12, zone = utc())
  finally:
    reader.close()
  removeFile(target)
  removeDir(tempDir)
  echo "tstream: built-in/custom date styles, 1904 serials and ISO offsets work"

proc assertSharedStringModes(root: string) =
  doAssert defaultReaderOptions().sharedStrings == ssmMemory
  let (dirFile, tempDir) = createTempFile("xl-stream-modes-", ".dir", getTempDir())
  close dirFile
  removeFile(tempDir)
  createDir(tempDir)
  let
    source = root / "tests" / "fixtures" / "calamine" /
      "rich_text_shared_strings.xlsx"
    target = tempDir / "shared.xlsx"
  copyFile(source, target)

  let pkg = openPackage(target)
  try:
    pkg.markDirty("xl/sharedStrings.xml", CraftedSharedStringsXml)
    pkg.markDirty("xl/worksheets/sheet1.xml", CraftedSharedSheetXml)
    pkg.save(target)
  finally:
    pkg.close()

  let expected = @["plain & simple", "rich run", "visible", "xAy", "last"]
  for mode in [ssmMemory, ssmLazy, ssmMmap]:
    let reader = openReader(target, XlReaderOptions(
      sharedStrings: mode, tempDir: tempDir))
    try:
      var values: seq[string] = @[]
      for row in reader.sheet(0).rows:
        for cell in row.cells:
          values.add cell.value
      doAssert values == expected, $mode & ": expected " & $expected &
        ", got " & $values
    finally:
      reader.close()

  for path in walkFiles(tempDir / "xl-sharedstrings-*"):
    doAssert false, "mmap temporary file was not removed: " & path
  removeFile(target)
  removeDir(tempDir)
  echo "tstream: memory, lazy and mmap sharedStrings modes agree"

proc main() =
  let root = repoRoot()
  smokeAllFixtures(root)
  assertFixtureValues(root)
  assertStrictAndGaps(root)
  assertCraftedTypes(root)
  assertDateSystems(root)
  assertSharedStringModes(root)

when isMainModule:
  main()
