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
  SparklineExtension = """<extLst><ext uri="{05C60535-1F16-4FD2-B633-F4F36F0B64E0F}">""" &
    """<x14:sparklineGroups xmlns:x14="http://schemas.microsoft.com/office/spreadsheetml/2009/9/main" """ &
    """xmlns:xm="http://schemas.microsoft.com/office/excel/2006/main">""" &
    """<x14:sparklineGroup type="line" displayHidden="0" minAxisType="individual" maxAxisType="group">""" &
    """<x14:colorSeries rgb="FF376092"/><x14:colorNegative rgb="FFD00000"/>""" &
    """<x14:sparklines><x14:sparkline><xm:f>Sheet1!A1:A4</xm:f>""" &
    """<xm:sqref>B1</xm:sqref></x14:sparkline>""" &
    """<x14:sparkline><xm:f>Sheet1!A5:A8</xm:f>""" &
    """<xm:sqref>B2</xm:sqref></x14:sparkline></x14:sparklines>""" &
    """</x14:sparklineGroup></x14:sparklineGroups></ext></extLst>"""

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

when isMainModule:
  let root = repoRoot()
  testLegacyPreservation(root)
  testNestedExtensionPreservation(root)
  echo "tests/unit/tsparklines.nim: OK"
