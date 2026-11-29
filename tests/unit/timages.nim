## Unit tests for Phase 5.6a image preservation.
##
## A legacy cell edit must keep drawing XML, drawing relationships and media
## bytes byte for byte. The worksheet `<drawing>` element, its relationships and
## content types are compared semantically because the legacy writer
## re-serialises those parts.

import std/[os, strutils]
import ../../xl
import ../../src/xl/opc
import ../../src/xl/xmlio/spandom
import ../../src/xl/zipio
import ../../tools/xmlcmp

const
  ImageFixture = "tests/fixtures/libxlsxwriter/image04.xlsx"
  EmptyDrawingFixture = "tests/fixtures/calamine/empty_sheet.xlsx"
  GraphicFrameFixture = "tests/fixtures/openpyxl/sample.xlsx"

proc repoRoot(): string =
  result = currentSourcePath().splitPath.head / ".." / ".."
  normalizePath(result)

proc tempPath(name: string): string =
  getTempDir() / "xl-images-" & name & ".xlsx"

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

proc preserveParts(root, fixture, name: string, parts: openArray[string],
                   drawingPart, drawingRelTarget: string) =
  let source = root / fixture
  var before: seq[string] = @[]
  for part in parts:
    before.add partText(source, part)
  let drawingBefore = childFragment(source, "xl/worksheets/sheet1.xml",
                                    "drawing")
  doAssert drawingBefore.len > 0

  let path = tempPath(name)
  var workbook = xl.load(source)
  workbook.sheet(0).cell("A1").value = "Changed"
  workbook.save(path)

  for i, part in parts:
    doAssert partText(path, part) == before[i], "changed part: " & part
  doAssert sameXml(parseXmlString(drawingBefore),
    parseXmlString(childFragment(path, "xl/worksheets/sheet1.xml", "drawing")))
  doAssert hasRelationshipSuffix(path, "xl/worksheets/sheet1.xml", "/drawing",
                                 drawingRelTarget)
  doAssert partContentType(path, drawingPart) ==
    partContentType(source, drawingPart)

  let reader = openReader(path)
  try:
    var changed = ""
    for row in reader.sheet(0).rows:
      if row.index == 0:
        changed = row.cell("A1").value
        break
    doAssert changed == "Changed"
  finally:
    reader.close()
  removeFile(path)

proc testBmpImagePreservation(root: string) =
  let parts = @["xl/drawings/drawing1.xml",
                "xl/drawings/_rels/drawing1.xml.rels",
                "xl/media/image1.bmp"]
  root.preserveParts(ImageFixture, "bmp", parts,
    "xl/drawings/drawing1.xml", "xl/drawings/drawing1.xml")
  let source = root / ImageFixture
  let path = tempPath("bmp-rels")
  var workbook = xl.load(source)
  workbook.sheet(0).cell("A1").value = "Changed"
  workbook.save(path)
  doAssert hasRelationshipSuffix(path, "xl/drawings/drawing1.xml", "/image",
                                 "xl/media/image1.bmp")
  doAssert partContentType(path, "xl/media/image1.bmp") ==
    partContentType(source, "xl/media/image1.bmp")
  removeFile(path)

proc testEmptyDrawingPreservation(root: string) =
  let parts = @["xl/drawings/drawing1.xml"]
  root.preserveParts(EmptyDrawingFixture, "empty", parts,
    "xl/drawings/drawing1.xml", "xl/drawings/drawing1.xml")

proc testGraphicFramePreservation(root: string) =
  var parts = @["xl/drawings/drawing1.xml",
                "xl/drawings/_rels/drawing1.xml.rels"]
  for i in 1 .. 6:
    parts.add "xl/charts/chart" & $i & ".xml"
  root.preserveParts(GraphicFrameFixture, "graphic-frame", parts,
    "xl/drawings/drawing1.xml", "xl/drawings/drawing1.xml")
  let source = root / GraphicFrameFixture
  let path = tempPath("chart-rels")
  var workbook = xl.load(source)
  workbook.sheet(0).cell("A1").value = "Changed"
  workbook.save(path)
  for i in 1 .. 6:
    doAssert hasRelationshipSuffix(path, "xl/drawings/drawing1.xml",
      "/chart", "xl/charts/chart" & $i & ".xml")
  removeFile(path)

when isMainModule:
  let root = repoRoot()
  testBmpImagePreservation(root)
  testEmptyDrawingPreservation(root)
  testGraphicFramePreservation(root)
  echo "tests/unit/timages.nim: OK"
