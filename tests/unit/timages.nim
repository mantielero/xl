## Unit tests for Phase 5.6a–5.6b images.
##
## A legacy cell edit must keep drawing XML, drawing relationships and media
## bytes byte for byte. The worksheet `<drawing>` element, its relationships and
## content types are compared semantically because the legacy writer
## re-serialises those parts. Synthetic drawings cover anchor kinds and media
## headers absent from the licensed corpus without adding new binary fixtures.

import std/[os, strutils]
import ../../xl
import ../../src/xl/opc
import ../../src/xl/xmlio/spandom
import ../../src/xl/zipio
import ../../src/xl/zipwriter
import ../../tools/xmlcmp

const
  ImageFixture = "tests/fixtures/libxlsxwriter/image04.xlsx"
  EmptyDrawingFixture = "tests/fixtures/calamine/empty_sheet.xlsx"
  GraphicFrameFixture = "tests/fixtures/openpyxl/sample.xlsx"
  SyntheticContentTypesXml = """<Default Extension="png" ContentType="image/png"/><Default Extension="jpeg" ContentType="image/jpeg"/><Default Extension="gif" ContentType="image/gif"/>"""
  SyntheticDrawingRelsXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/image1.bmp"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/image2.png"/><Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/image3.jpeg"/><Relationship Id="rId4" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="../media/image4.gif"/></Relationships>"""
  SyntheticDrawingXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><xdr:twoCellAnchor editAs="oneCell"><xdr:from><xdr:col>4</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>8</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from><xdr:to><xdr:col>4</xdr:col><xdr:colOff>304800</xdr:colOff><xdr:row>9</xdr:row><xdr:rowOff>114300</xdr:rowOff></xdr:to><xdr:pic><xdr:nvPicPr><xdr:cNvPr id="2" name="Picture 1" descr="red.bmp"/><xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr><xdr:blipFill><a:blip r:embed="rId1"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill><xdr:spPr><a:xfrm><a:off x="2438400" y="1524000"/><a:ext cx="304800" cy="304800"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic><xdr:clientData/></xdr:twoCellAnchor><xdr:oneCellAnchor><xdr:from><xdr:col>0</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>0</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from><xdr:ext cx="914400" cy="914400"/><xdr:pic><xdr:nvPicPr><xdr:cNvPr id="3" name="Picture 2" descr="green.png"/><xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr><xdr:blipFill><a:blip r:embed="rId2"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill><xdr:spPr><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic><xdr:clientData/></xdr:oneCellAnchor><xdr:absoluteAnchor><xdr:pos x="0" y="0"/><xdr:ext cx="914400" cy="914400"/><xdr:pic><xdr:nvPicPr><xdr:cNvPr id="4" name="Picture 3" descr="blue.jpeg"/><xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr><xdr:blipFill><a:blip r:embed="rId3"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill><xdr:spPr><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic><xdr:clientData/></xdr:absoluteAnchor><xdr:absoluteAnchor><xdr:pos x="914400" y="0"/><xdr:ext cx="914400" cy="914400"/><xdr:pic><xdr:nvPicPr><xdr:cNvPr id="5" name="Picture 4" descr="yellow.gif"/><xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr><xdr:blipFill><a:blip r:embed="rId4"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill><xdr:spPr><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic><xdr:clientData/></xdr:absoluteAnchor></xdr:wsDr>"""
  SyntheticPngBytes = "\x89PNG\r\n\x1a\nsynthetic-png"
  SyntheticJpegBytes = "\xff\xd8\xffsynthetic-jpeg"
  SyntheticGifBytes = "GIF89asynthetic-gif"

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

proc makeSyntheticImageSource(root: string): string =
  ## Add synthetic anchors and media headers to the licensed BMP fixture.
  let source = root / ImageFixture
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
      content = content.replace("</Types>", SyntheticContentTypesXml & "</Types>")
    of "xl/drawings/drawing1.xml":
      content = SyntheticDrawingXml
    of "xl/drawings/_rels/drawing1.xml.rels":
      content = SyntheticDrawingRelsXml
    else: discard
    writer.addEntry(entry.name, content, stored = true)
  writer.addEntry("xl/media/image2.png", SyntheticPngBytes, stored = true)
  writer.addEntry("xl/media/image3.jpeg", SyntheticJpegBytes, stored = true)
  writer.addEntry("xl/media/image4.gif", SyntheticGifBytes, stored = true)
  writer.close()

proc testSyntheticAnchorPreservation(root: string) =
  let source = makeSyntheticImageSource(root)
  let parts = @["xl/drawings/drawing1.xml",
                "xl/drawings/_rels/drawing1.xml.rels",
                "xl/media/image1.bmp", "xl/media/image2.png",
                "xl/media/image3.jpeg", "xl/media/image4.gif"]
  var before: seq[string] = @[]
  for part in parts:
    before.add partText(source, part)

  let path = tempPath("synthetic")
  var workbook = xl.load(source)
  workbook.sheet(0).cell("A1").value = "Changed"
  workbook.save(path)

  for i, part in parts:
    doAssert partText(path, part) == before[i], "changed part: " & part
  for part in parts:
    if part.endsWith(".rels"): continue
    doAssert partContentType(path, part) == partContentType(source, part)
  for item in @[("png", "xl/media/image2.png"),
                 ("jpeg", "xl/media/image3.jpeg"),
                 ("gif", "xl/media/image4.gif")]:
    let extension = item[0]
    let part = item[1]
    doAssert hasRelationshipSuffix(path, "xl/drawings/drawing1.xml",
      "/image", part)
    doAssert partContentType(path, part).endsWith("/" & extension)

  let drawingXml = partText(path, "xl/drawings/drawing1.xml")
  doAssert drawingXml.contains("<xdr:twoCellAnchor")
  doAssert drawingXml.contains("<xdr:oneCellAnchor")
  doAssert drawingXml.contains("<xdr:absoluteAnchor")
  doAssert drawingXml.find("yellow.gif") > 0
  removeFile(path)
  removeFile(source)

when isMainModule:
  let root = repoRoot()
  testBmpImagePreservation(root)
  testEmptyDrawingPreservation(root)
  testGraphicFramePreservation(root)
  testSyntheticAnchorPreservation(root)
  echo "tests/unit/timages.nim: OK"
