## Unit tests for Phase 5.7a chart preservation.
##
## A legacy cell edit must keep chart XML, drawing relationships and embedded
## workbook data byte for byte. The licensed `openpyxl/sample.xlsx` fixture has
## six line charts but no external data, so one chart relationship and its
## embedded part are synthesised at test time without adding a binary fixture.

import std/[os, strutils]
import ../../xl
import ../../src/xl/opc
import ../../src/xl/xmlio/spandom
import ../../src/xl/zipio
import ../../src/xl/zipwriter
import ../../tools/xmlcmp

const
  ChartFixture = "tests/fixtures/openpyxl/sample.xlsx"
  SyntheticChartRelsXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/externalData" Target="../embeddings/workbook1.xlsx"/></Relationships>"""
  SyntheticExternalTypeXml = """<Default Extension="xlsx" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"/>"""
  SyntheticExternalBytes = "PK\x03\x04synthetic external workbook"

proc repoRoot(): string =
  result = currentSourcePath().splitPath.head / ".." / ".."
  normalizePath(result)

proc tempPath(name: string): string =
  getTempDir() / "xl-charts-" & name & ".xlsx"

proc partText(path, part: string): string =
  let zip = openZip(path)
  defer: zip.close()
  zip.readEntry(part)

proc childFragment(path, part, name: string): string =
  let doc = parseSpandom(partText(path, part))
  let node = doc.root.findChild(name)
  if node == nil: "" else: doc.serializeNode(node)

proc hasRelationshipSuffix(path, sourcePart, kind, target: string): bool =
  let pkg = openPackage(path)
  defer: pkg.close()
  for rel in pkg.relationships(sourcePart):
    if rel.mode == tmInternal and rel.kind.endsWith(kind) and
       rel.target.endsWith(target):
      return true

proc partContentType(path, part: string): string =
  let pkg = openPackage(path)
  defer: pkg.close()
  pkg.part(part).contentType

proc chartParts(): seq[string] =
  for i in 1 .. 6:
    result.add "xl/charts/chart" & $i & ".xml"

proc editAndSave(source, path: string) =
  var workbook = xl.load(source)
  workbook.sheet(0).cell("A1").value = "Changed"
  workbook.save(path)

proc testChartPreservation(root: string) =
  let source = root / ChartFixture
  var parts = @["xl/drawings/drawing1.xml",
                "xl/drawings/_rels/drawing1.xml.rels"]
  for part in chartParts():
    parts.add part
  var before: seq[string] = @[]
  for part in parts:
    before.add partText(source, part)
  let drawingBefore = childFragment(source, "xl/worksheets/sheet1.xml",
                                    "drawing")

  let path = tempPath("preservation")
  editAndSave(source, path)
  for i, part in parts:
    doAssert partText(path, part) == before[i], "changed part: " & part
  doAssert sameXml(parseXmlString(drawingBefore),
    parseXmlString(childFragment(path, "xl/worksheets/sheet1.xml", "drawing")))
  for part in chartParts():
    doAssert hasRelationshipSuffix(path, "xl/drawings/drawing1.xml", "/chart",
                                   part)
    doAssert partContentType(path, part) == partContentType(source, part)

  let reader = openReader(path)
  try:
    var changed = ""
    for row in reader.sheet(0).rows:
      if row.index == 0:
        changed = row.cell("A1").value
        break
    doAssert changed == "Changed"
    doAssert reader.sheet(0).images.len == 0
  finally:
    reader.close()
  removeFile(path)

proc makeSyntheticChartSource(root: string): string =
  ## Add one external-data relationship and embedded part to the licensed file.
  let source = root / ChartFixture
  result = tempPath("synthetic-source")
  let zip = openZip(source)
  defer: zip.close()
  var writer = openZipWriter(result)
  for entry in zip.entries:
    if entry.kind != zkFile: continue
    var content = zip.readEntry(entry.name)
    case entry.name
    of "[Content_Types].xml":
      doAssert content.find("</Types>") > 0
      content = content.replace("</Types>", SyntheticExternalTypeXml & "</Types>")
    of "xl/charts/chart1.xml":
      const marker = "</c:chartSpace>"
      doAssert content.find(marker) > 0
      content = content.replace(marker, "<c:externalData r:id=\"rId1\"/>" & marker)
    else: discard
    writer.addEntry(entry.name, content, stored = true)
  writer.addEntry("xl/charts/_rels/chart1.xml.rels", SyntheticChartRelsXml,
                  stored = true)
  writer.addEntry("xl/embeddings/workbook1.xlsx", SyntheticExternalBytes,
                  stored = true)
  writer.close()

proc testExternalDataPreservation(root: string) =
  let source = makeSyntheticChartSource(root)
  let parts = @["xl/charts/chart1.xml",
                "xl/charts/_rels/chart1.xml.rels",
                "xl/embeddings/workbook1.xlsx"]
  var before: seq[string] = @[]
  for part in parts:
    before.add partText(source, part)

  let path = tempPath("external-data")
  editAndSave(source, path)
  for i, part in parts:
    doAssert partText(path, part) == before[i], "changed part: " & part
  doAssert partText(path, "xl/charts/chart1.xml").contains(
    "<c:externalData r:id=\"rId1\"/>")
  doAssert hasRelationshipSuffix(path, "xl/charts/chart1.xml", "/externalData",
    "xl/embeddings/workbook1.xlsx")
  doAssert partContentType(path, "xl/embeddings/workbook1.xlsx") ==
    partContentType(source, "xl/embeddings/workbook1.xlsx")
  discard xl.load(path)
  removeFile(source)
  removeFile(path)

when isMainModule:
  let root = repoRoot()
  testChartPreservation(root)
  testExternalDataPreservation(root)
  echo "tests/unit/tcharts.nim: OK"
