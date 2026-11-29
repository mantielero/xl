## Unit tests for Phase 5.5a–5.5b comments.
##
## A legacy cell edit must keep the comment bodies, their VML shapes, the
## `<legacyDrawing>` element, the worksheet relationships and the content types
## of the licensed openpyxl fixture. The streaming reader exposes authors,
## cell references and decoded note text without loading `sheetData`.

import std/[os, strutils]
import ../../xl
import ../../src/xl/opc
import ../../src/xl/xmlio/spandom
import ../../src/xl/zipio
import ../../tools/xmlcmp

const CommentFixture = "tests/fixtures/openpyxl/comments.xlsx"

proc repoRoot(): string =
  result = currentSourcePath().splitPath.head / ".." / ".."
  normalizePath(result)

proc tempPath(name: string): string =
  getTempDir() / "xl-comments-" & name & ".xlsx"

proc partText(path, part: string): string =
  let zip = openZip(path)
  defer: zip.close()
  zip.readEntry(part)

proc childFragment(path, part, name: string): string =
  let doc = parseSpandom(partText(path, part))
  let node = doc.root.findChild(name)
  if node == nil: "" else: doc.serializeNode(node)

proc hasRelationship(path, sourcePart, kind, target: string): bool =
  let pkg = openPackage(path)
  defer: pkg.close()
  for rel in pkg.relationships(sourcePart):
    if rel.mode == tmInternal and rel.kind.endsWith(kind) and
       rel.target == target:
      return true

proc partContentType(path, part: string): string =
  let pkg = openPackage(path)
  defer: pkg.close()
  pkg.part(part).contentType

proc expectReadError(body: proc()) =
  try:
    body()
    doAssert false, "expected XlXmlFormatError"
  except XlXmlFormatError:
    discard

proc testTypedLegacyNotes(root: string) =
  let reader = openReader(root / CommentFixture)
  try:
    let sheet = reader.sheet(0)
    doAssert sheet.comments.len == 6
    doAssert sheet.comments[0].reference == "A1"
    doAssert sheet.comments[0].author == "Cuke"
    doAssert sheet.comments[0].authorId == 0
    doAssert sheet.comments[0].partName == "xl/comments1.xml"
    doAssert sheet.comments[0].text.startsWith("Cuke:")
    doAssert sheet.comments[0].text.contains("First Comment")
    doAssert sheet.comments[5].reference == "B9"
    doAssert sheet.comments[5].author == "Not Cuke"
    doAssert sheet.comments[5].authorId == 1
    doAssert sheet.comments[5].text.contains("Because it has a different author")

    let sheet3 = reader.sheet(2)
    doAssert sheet3.comments.len == 1
    doAssert sheet3.comments[0].reference == "A1"
    doAssert sheet3.comments[0].author == "Not Cuke"
    doAssert sheet3.comments[0].authorId == 0
    doAssert sheet3.comments[0].partName == "xl/comments2.xml"
    doAssert sheet3.comments[0].text == "comment has one run"
  finally:
    reader.close()

proc testCommentsMetadataOption(root: string) =
  let reader = openReader(root / CommentFixture,
    XlReaderOptions(readSheetMetadata: false))
  try:
    doAssert reader.sheet(0).comments.len == 0
    doAssert reader.sheet(2).comments.len == 0
  finally:
    reader.close()

proc testMalformedComments(root: string) =
  let source = root / CommentFixture
  let path = tempPath("malformed")
  let pkg = openPackage(source)
  pkg.markDirty("xl/comments1.xml",
    "<comments xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">" &
    "<authors><author>Cuke</author></authors><commentList>" &
    "<comment ref=\"A1\" authorId=\"9\"><text>bad</text></comment>" &
    "</commentList></comments>")
  pkg.save(path)
  pkg.close()
  expectReadError(proc() =
    let reader = openReader(path)
    defer: reader.close()
    discard reader.sheet(0).comments.len)
  removeFile(path)

proc testLegacyNotePreservation(root: string) =
  let source = root / CommentFixture
  let parts = @[
    "xl/comments1.xml", "xl/comments2.xml",
    "xl/drawings/vmlDrawing1.vml", "xl/drawings/vmlDrawing2.vml"
  ]
  var before: seq[string] = @[]
  for part in parts:
    before.add partText(source, part)
  let drawingBefore = childFragment(source, "xl/worksheets/sheet1.xml",
                                    "legacyDrawing")
  let drawingBefore3 = childFragment(source, "xl/worksheets/sheet3.xml",
                                     "legacyDrawing")

  let path = tempPath("legacy")
  var workbook = xl.load(source)
  workbook.sheet(0).cell("A1").value = "Changed"
  workbook.sheet(2).cell("A1").value = "Changed too"
  workbook.save(path)

  for i, part in parts:
    doAssert partText(path, part) == before[i], "changed part: " & part
  doAssert sameXml(parseXmlString(drawingBefore),
                   parseXmlString(childFragment(path,
                     "xl/worksheets/sheet1.xml", "legacyDrawing")))
  doAssert sameXml(parseXmlString(drawingBefore3),
                   parseXmlString(childFragment(path,
                     "xl/worksheets/sheet3.xml", "legacyDrawing")))

  doAssert hasRelationship(path, "xl/worksheets/sheet1.xml", "/comments",
                           "xl/comments1.xml")
  doAssert hasRelationship(path, "xl/worksheets/sheet1.xml", "/vmlDrawing",
                           "xl/drawings/vmlDrawing1.vml")
  doAssert hasRelationship(path, "xl/worksheets/sheet3.xml", "/comments",
                           "xl/comments2.xml")
  doAssert hasRelationship(path, "xl/worksheets/sheet3.xml", "/vmlDrawing",
                           "xl/drawings/vmlDrawing2.vml")
  doAssert partContentType(path, "xl/comments1.xml") ==
    partContentType(source, "xl/comments1.xml")
  doAssert partContentType(path, "xl/drawings/vmlDrawing1.vml") ==
    partContentType(source, "xl/drawings/vmlDrawing1.vml")

  let reader = openReader(path)
  try:
    let sheet = reader.sheet(0)
    var changed = ""
    for row in sheet.rows:
      if row.index == 0:
        changed = row.cell("A1").value
        break
    doAssert changed == "Changed"
  finally:
    reader.close()
  removeFile(path)

when isMainModule:
  let root = repoRoot()
  testTypedLegacyNotes(root)
  testCommentsMetadataOption(root)
  testMalformedComments(root)
  testLegacyNotePreservation(root)
  echo "tests/unit/tcomments.nim: OK"
