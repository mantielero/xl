## Tests for Phase 5.9 document properties.
##
## Core, extended and custom properties must survive a legacy cell edit byte for
## byte, including fields outside the legacy 13-field typed view. The streaming
## reader and writer expose typed values with XML parity against licensed parts.

import std/[os, strutils]
import ../../xl
import ../../src/xl/opc
import ../../src/xl/zipio
import ../../src/xl/zipwriter

const
  LegacyPropertyFixtures = [
    "tests/fixtures/calamine/date_1904.xlsx",
    "tests/fixtures/openpyxl/sample.xlsx"
  ]
  StrictPropertyFixture = "tests/fixtures/apache_poi/SampleSS.strict.xlsx"
  PropertyParts = ["docProps/core.xml", "docProps/app.xml"]
  CustomPropertiesXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>""" &
    """<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/custom-properties" """ &
    """xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes">""" &
    """<property fmtid="{D5CDD505-2E9C-101B-9397-08002B2CF9AE}" pid="2" name="Reviewer">""" &
    """<vt:lpwstr>Alice &amp; Bob</vt:lpwstr></property>""" &
    """<property fmtid="{D5CDD505-2E9C-101B-9397-08002B2CF9AE}" pid="3" name="Score">""" &
    """<vt:r8>4.5</vt:r8></property></Properties>"""

proc repoRoot(): string =
  result = currentSourcePath().splitPath.head / ".." / ".."
  normalizePath(result)

proc tempPath(name: string): string =
  getTempDir() / "xl-docprops-" & name

proc partText(path, part: string): string =
  let zip = openZip(path)
  defer: zip.close()
  zip.readEntry(part)

proc hasPart(path, part: string): bool =
  let zip = openZip(path)
  defer: zip.close()
  zip.hasEntry(part)

proc editAndSave(source, path: string) =
  var workbook = xl.load(source)
  workbook.sheet(0).cell("A1").value = "Changed"
  workbook.save(path)

proc makeCustomSource(root: string): string =
  ## Add custom properties to a licensed workbook with a minimal custom part.
  let source = root / "tests/fixtures/calamine/date_1904.xlsx"
  result = tempPath("custom-source.xlsx")
  let zip = openZip(source)
  defer: zip.close()
  var writer = openZipWriter(result)
  for entry in zip.entries:
    if entry.kind != zkFile: continue
    var content = zip.readEntry(entry.name)
    case entry.name
    of "[Content_Types].xml":
      doAssert content.find("</Types>") > 0
      content = content.replace("</Types>",
        """<Override PartName="/docProps/custom.xml" ContentType="application/vnd.openxmlformats-officedocument.custom-properties+xml"/>""" &
        "</Types>")
    of "_rels/.rels":
      doAssert content.find("</Relationships>") > 0
      content = content.replace("</Relationships>",
        """<Relationship Id="rIdCustom" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/custom-properties" Target="docProps/custom.xml"/>""" &
        "</Relationships>")
    of "docProps/custom.xml":
      content = CustomPropertiesXml
    else: discard
    writer.addEntry(entry.name, content, stored = true)
  writer.close()

proc assertPropertiesPreserved(source, path: string) =
  for part in PropertyParts:
    doAssert partText(path, part) == partText(source, part), "changed " & part

proc testLegacyPreservation(root: string) =
  for fixture in LegacyPropertyFixtures:
    let source = root / fixture
    let path = tempPath("legacy-" & lastPathPart(fixture))
    editAndSave(source, path)
    assertPropertiesPreserved(source, path)
    removeFile(path)

  let source = makeCustomSource(root)
  let path = tempPath("legacy-custom.xlsx")
  editAndSave(source, path)
  doAssert partText(path, "docProps/custom.xml") == CustomPropertiesXml
  doAssert hasPart(path, "docProps/custom.xml")
  removeFile(source)
  removeFile(path)

proc testOpcPreservation(root: string) =
  ## Strict OOXML property parts are opaque to the legacy editor; the OPC layer
  ## must still copy them verbatim when the package is saved.
  let source = root / StrictPropertyFixture
  let path = tempPath("strict-opc.xlsx")
  let pkg = openPackage(source)
  pkg.save(path)
  pkg.close()
  assertPropertiesPreserved(source, path)
  let reader = openReader(path)
  defer: reader.close()
  doAssert reader.sheet(0).name.len > 0
  removeFile(path)

proc hasEmptyElement(xml, name: string): bool =
  xml.contains("<" & name & "></" & name & ">") or
    xml.contains("<" & name & "/>") or
    xml.contains("<" & name & " />")

proc testTypedReading(root: string) =
  let transitional = openReader(root / "tests/fixtures/openpyxl/sample.xlsx")
  doAssert transitional.properties.creator == "xl-fixture"
  doAssert transitional.properties.application == "Microsoft Macintosh Excel"
  doAssert transitional.properties.company == "None"
  doAssert transitional.properties.created == "2017-05-02T15:02:26Z"
  doAssert transitional.properties.modified == "2017-05-02T15:21:36Z"
  doAssert transitional.properties.custom.len == 0
  transitional.close()

  let strict = openReader(root / "tests/fixtures/apache_poi/SampleSS.strict.xlsx")
  doAssert strict.properties.title == "Sample Spreadsheet"
  doAssert strict.properties.subject == "Spreadsheet for testing"
  doAssert strict.properties.keywords == "Testing Sample Formulas"
  doAssert strict.properties.creator == "xl-fixture"
  doAssert strict.properties.description ==
    "This is a sample spreadsheet, for use when testing things"
  doAssert strict.properties.application == "Microsoft Excel"
  strict.close()

  let source = makeCustomSource(root)
  let reader = openReader(source)
  doAssert reader.properties.custom.len == 2
  doAssert reader.properties.custom[0].name == "Reviewer"
  doAssert reader.properties.custom[0].value == "Alice & Bob"
  doAssert reader.properties.custom[0].kind == xcptText
  doAssert reader.properties.custom[1].name == "Score"
  doAssert reader.properties.custom[1].value == "4.5"
  doAssert reader.properties.custom[1].kind == xcptNumber
  reader.close()

  let minimal = openReader(source,
    XlReaderOptions(readDocumentProperties: false))
  doAssert minimal.properties.title == ""
  doAssert minimal.properties.custom.len == 0
  minimal.close()
  removeFile(source)

proc testChangedProperties(root: string) =
  ## Changing one typed field must not drop fields outside the 13-field view.
  let source = root / "tests/fixtures/calamine/date_1904.xlsx"
  let path = tempPath("changed-core.xlsx")
  var workbook = xl.load(source)
  workbook.properties.title = "New title"
  workbook.save(path)
  let core = partText(path, "docProps/core.xml")
  doAssert "<dc:title>New title</dc:title>" in core
  doAssert "<dc:language>en-US</dc:language>" in core
  doAssert "<cp:revision>6</cp:revision>" in core
  doAssert hasEmptyElement(core, "dc:subject")
  doAssert hasEmptyElement(core, "dc:description")
  removeFile(path)

when isMainModule:
  let root = repoRoot()
  testLegacyPreservation(root)
  testTypedReading(root)
  testChangedProperties(root)
  testOpcPreservation(root)
  echo "tests/unit/tdocprops.nim: OK"
