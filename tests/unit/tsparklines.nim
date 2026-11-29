## Tests for Phase 5.10 sparklines.
##
## Worksheet-level x14 sparkline groups must survive a legacy cell edit byte for
## byte. The streaming reader exposes typed groups and the writer emits them in
## an ECMA-376 extension block with XML parity against licensed reference XML.

import std/[os, strutils]
import ../../xl
import ../../src/xl/xmlio/spandom
import ../../src/xl/zipio
import ../../src/xl/zipwriter

const
  EmptyFixture = "tests/fixtures/calamine/empty_sheet.xlsx"
  FormattingFixture = "tests/fixtures/openpyxl/conditional_formatting.xlsx"
  SheetPart = "xl/worksheets/sheet1.xml"
  SparklineGroupLine = """<x14:sparklineGroup type="line" displayHidden="1" """ &
    """minAxisType="individual" maxAxisType="custom" min="0" max="10" """ &
    """lineWeight="1.5" displayEmptyCellsAs="zero" markers="1" high="1" """ &
    """low="0" first="0" last="0" negative="1" displayXAxis="1" """ &
    """rightToLeft="0">""" &
    """<x14:colorSeries rgb="FF376092"/><x14:colorNegative rgb="FFD00000"/>""" &
    """<x14:colorAxis theme="3"/><x14:colorMarkers indexed="12" tint="0.5"/>""" &
    """<x14:sparklines><x14:sparkline><xm:f>Sheet1!A1:A4</xm:f>""" &
    """<xm:sqref>B1</xm:sqref></x14:sparkline>""" &
    """<x14:sparkline><xm:f>Sheet1!A5:A8</xm:f>""" &
    """<xm:sqref>B2</xm:sqref></x14:sparkline></x14:sparklines>""" &
    """</x14:sparklineGroup>"""
  SparklineGroupColumn = """<x14:sparklineGroup type="column">""" &
    """<x14:colorSeries rgb="FF00B050"/><x14:sparklines><x14:sparkline>""" &
    """<xm:f>Sheet1!C1:C4</xm:f><xm:sqref>C1</xm:sqref></x14:sparkline>""" &
    """</x14:sparklines></x14:sparklineGroup>"""
  SparklineGroupStacked = """<x14:sparklineGroup type="stacked">""" &
    """<x14:colorSeries rgb="FFFFC000"/><x14:sparklines><x14:sparkline>""" &
    """<xm:f>Sheet1!D1:D4</xm:f><xm:sqref>D1</xm:sqref></x14:sparkline>""" &
    """</x14:sparklines></x14:sparklineGroup>"""
  SparklineExtension = """<extLst><ext uri="{05C60535-1F16-4FD2-B633-F4F36F0B64E0F}">""" &
    """<x14:sparklineGroups xmlns:x14="http://schemas.microsoft.com/office/spreadsheetml/2009/9/main" """ &
    """xmlns:xm="http://schemas.microsoft.com/office/excel/2006/main">""" &
    SparklineGroupLine & SparklineGroupColumn & SparklineGroupStacked &
    """</x14:sparklineGroups></ext></extLst>"""

proc repoRoot(): string =
  result = currentSourcePath().splitPath.head / ".." / ".."
  normalizePath(result)

proc tempPath(name: string): string =
  getTempDir() / "xl-sparklines-" & name

proc partText(path, part: string): string =
  let zip = openZip(path)
  defer: zip.close()
  zip.readEntry(part)

proc extensionFragment(path: string): string =
  let doc = parseSpandom(partText(path, SheetPart))
  let node = doc.root.findChild("extLst")
  if node == nil: "" else: doc.serializeNode(node)

proc makeSparklineSource(root: string): string =
  ## Add a licensed Excel-shaped sparkline extension to the empty fixture.
  let source = root / EmptyFixture
  result = tempPath("source.xlsx")
  let zip = openZip(source)
  defer: zip.close()
  var writer = openZipWriter(result)
  for entry in zip.entries:
    if entry.kind != zkFile: continue
    var content = zip.readEntry(entry.name)
    if entry.name == SheetPart:
      doAssert not content.contains("<extLst")
      doAssert content.find("</worksheet>") > 0
      content = content.replace("</worksheet>", SparklineExtension &
                                "</worksheet>")
    writer.addEntry(entry.name, content, stored = true)
  writer.close()

proc testLegacyPreservation(root: string) =
  let source = makeSparklineSource(root)
  let path = tempPath("legacy.xlsx")
  var workbook = xl.load(source)
  workbook.sheet(0).cell("A1").value = "Changed"
  workbook.save(path)
  doAssert partText(path, SheetPart).contains(SparklineExtension),
    "legacy edit changed the sparkline extension"
  doAssert extensionFragment(path) == extensionFragment(source)
  removeFile(source)
  removeFile(path)

proc testNestedExtensionPreservation(root: string) =
  ## A rule-level `<extLst>` must not be mistaken for the worksheet-level one.
  let source = root / FormattingFixture
  let before = extensionFragment(source)
  doAssert before.len > 0
  let path = tempPath("nested.xlsx")
  var workbook = xl.load(source)
  workbook.sheet(0).cell("A1").value = "Changed"
  workbook.save(path)
  doAssert extensionFragment(path) == before
  removeFile(path)

proc testTypedSparklineReading(root: string) =
  ## The streaming reader exposes x14 groups without loading a worksheet DOM.
  let source = makeSparklineSource(root)
  defer: removeFile(source)
  let reader = openReader(source)
  defer: reader.close()
  let sheet = reader.sheet(0)
  doAssert sheet.hasExtensions
  doAssert sheet.sparklines.len == 3

  let line = sheet.sparklines[0]
  doAssert line.kind == xskLine
  doAssert line.kindText == "line"
  doAssert line.minAxis == xsakIndividual
  doAssert line.maxAxis == xsakCustom
  doAssert line.maxAxisText == "custom"
  doAssert line.minValue == "0"
  doAssert line.maxValue == "10"
  doAssert line.lineWeight == 1.5
  doAssert line.emptyCells == "zero"
  doAssert line.displayHidden
  doAssert line.markers
  doAssert line.high
  doAssert not line.low
  doAssert not line.first
  doAssert not line.last
  doAssert line.negative
  doAssert line.displayXAxis
  doAssert not line.rightToLeft
  doAssert line.colors.len == 4
  doAssert line.colors[0].kind == xsckSeries
  doAssert line.colors[0].rgb == "FF376092"
  doAssert line.colors[1].kind == xsckNegative
  doAssert line.colors[1].rgb == "FFD00000"
  doAssert line.colors[2].kind == xsckAxis
  doAssert line.colors[2].theme == "3"
  doAssert line.colors[3].kind == xsckMarkers
  doAssert line.colors[3].indexed == "12"
  doAssert line.colors[3].tint == "0.5"
  doAssert line.sparklines.len == 2
  doAssert line.sparklines[0].formula == "Sheet1!A1:A4"
  doAssert line.sparklines[0].location == "B1"
  doAssert line.sparklines[1].formula == "Sheet1!A5:A8"
  doAssert line.sparklines[1].location == "B2"

  let column = sheet.sparklines[1]
  doAssert column.kind == xskColumn
  doAssert column.minAxis == xsakIndividual
  doAssert column.maxAxis == xsakGroup
  doAssert column.colors.len == 1
  doAssert column.colors[0].kind == xsckSeries
  doAssert column.colors[0].rgb == "FF00B050"
  doAssert column.sparklines.len == 1
  doAssert column.sparklines[0].formula == "Sheet1!C1:C4"
  doAssert column.sparklines[0].location == "C1"

  let stacked = sheet.sparklines[2]
  doAssert stacked.kind == xskStacked
  doAssert stacked.sparklines[0].formula == "Sheet1!D1:D4"
  doAssert stacked.sparklines[0].location == "D1"

  let noMetadata = openReader(source, XlReaderOptions(readSheetMetadata: false))
  defer: noMetadata.close()
  doAssert noMetadata.sheet(0).sparklines.len == 0

when isMainModule:
  let root = repoRoot()
  testLegacyPreservation(root)
  testNestedExtensionPreservation(root)
  testTypedSparklineReading(root)
  echo "tests/unit/tsparklines.nim: OK"
