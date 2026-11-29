## Unit tests for Phase 5.5a–5.5c comments.
##
## A legacy cell edit must keep the comment bodies, their VML shapes, the
## `<legacyDrawing>` element, the worksheet relationships and the content types
## of the licensed openpyxl fixture. The streaming reader exposes authors,
## cell references and decoded note text; the writer emits matching comments,
## VML and OPC parts with XML parity against that fixture.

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

proc expectWriteError(body: proc()) =
  try:
    body()
    doAssert false, "expected XlWriteError"
  except XlWriteError:
    discard

proc commentsFromFixture(root: string): seq[XlComment] =
  let reader = openReader(root / CommentFixture)
  try:
    for comment in reader.sheet(0).comments:
      result.add comment
  finally:
    reader.close()

proc relationshipIds(path, sourcePart: string): seq[string] =
  let pkg = openPackage(path)
  defer: pkg.close()
  for rel in pkg.relationships(sourcePart):
    result.add rel.id

proc testTypedLegacyNotes(root: string) =
  let reader = openReader(root / CommentFixture)
  try:
    let sheet = reader.sheet(0)
    doAssert sheet.comments.len == 6
    doAssert sheet.comments[0].reference == "A1"
    doAssert sheet.comments[0].author == "Cuke"
    doAssert sheet.comments[0].authorId == 0
    doAssert sheet.comments[0].partName == "xl/comments1.xml"
    doAssert sheet.comments[0].textXml.contains("<r>")
    doAssert sheet.comments[0].shapeXml.contains("ClientData")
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

proc testWriterParity(root: string) =
  let expected = commentsFromFixture(root)
  let source = root / CommentFixture
  let path = tempPath("written")
  var writer = openStreamingWriter(path, "Sheet1",
    XlWriteOptions(compression: false))
  writer.setComments(expected)
  writer.close()

  doAssert sameXml(parseXmlString(partText(source, "xl/comments1.xml")),
                   parseXmlString(partText(path, "xl/comments1.xml")))
  doAssert sameXml(
    parseXmlString(partText(source, "xl/drawings/vmlDrawing1.vml")),
    parseXmlString(partText(path, "xl/drawings/vmlDrawing1.vml")))
  doAssert sameXml(
    parseXmlString(childFragment(source, "xl/worksheets/sheet1.xml",
                                 "legacyDrawing")),
    parseXmlString(childFragment(path, "xl/worksheets/sheet1.xml",
                                 "legacyDrawing")))
  doAssert hasRelationship(path, "xl/worksheets/sheet1.xml", "/comments",
                           "xl/comments1.xml")
  doAssert hasRelationship(path, "xl/worksheets/sheet1.xml", "/vmlDrawing",
                           "xl/drawings/vmlDrawing1.vml")
  doAssert partContentType(path, "xl/comments1.xml") ==
    "application/vnd.openxmlformats-officedocument.spreadsheetml.comments+xml"
  doAssert partContentType(path, "xl/drawings/vmlDrawing1.vml") ==
    "application/vnd.openxmlformats-officedocument.vmlDrawing"

  let reader = openReader(path)
  try:
    let sheet = reader.sheet(0)
    doAssert sheet.comments.len == expected.len
    for i, comment in expected:
      doAssert sheet.comments[i].reference == comment.reference
      doAssert sheet.comments[i].author == comment.author
      doAssert sheet.comments[i].text == comment.text
      doAssert sheet.comments[i].shapeXml.len > 0
  finally:
    reader.close()
  removeFile(path)

proc testWriterValidation(root: string) =
  let comments = commentsFromFixture(root)
  var badReference = comments[0]
  badReference.reference = "A1:B2"
  var badAuthor = comments[0]
  badAuthor.authorId = -1
  var conflicting = comments[0]
  conflicting.author = "Someone else"
  var badText = comments[0]
  badText.textXml = "<comment/>"
  var badShape = comments[0]
  badShape.shapeXml = "<v:shape/>"

  let path = tempPath("invalid")
  var writer = openStreamingWriter(path, "Sheet1",
    XlWriteOptions(compression: false))
  try:
    expectWriteError(proc() = writer.setComments(@[]))
    expectWriteError(proc() = writer.setComments(@[badReference]))
    expectWriteError(proc() = writer.setComments(@[badAuthor]))
    expectWriteError(proc() = writer.setComments(@[comments[0], conflicting]))
    expectWriteError(proc() = writer.setComments(@[badText]))
    expectWriteError(proc() = writer.setComments(@[badShape]))
    writer.setComments(@[comments[0]])
    expectWriteError(proc() = writer.setComments(@[comments[0]]))
  finally:
    writer.close()

  let reader = openReader(path)
  try:
    doAssert reader.sheet(0).comments.len == 1
  finally:
    reader.close()
  removeFile(path)

proc testCoexistenceWithTables(root: string) =
  let comments = commentsFromFixture(root)
  let table = XlTable(
    id: 1, name: "Notes", displayName: "Notes", reference: "D1:E3",
    columns: @[XlTableColumn(id: 1, name: "Key"),
               XlTableColumn(id: 2, name: "Value")],
    styleInfo: XlTableStyleInfo(name: "TableStyleLight1",
                                showRowStripes: true))
  let path = tempPath("coexistence")
  var writer = openStreamingWriter(path, "Sheet1",
    XlWriteOptions(compression: false))
  writer.setComments(comments)
  writer.setTables(@[table])
  writer.close()

  let ids = relationshipIds(path, "xl/worksheets/sheet1.xml")
  doAssert ids.len == 3
  doAssert ids[0] != ids[1] and ids[0] != ids[2] and ids[1] != ids[2]
  doAssert hasRelationship(path, "xl/worksheets/sheet1.xml", "/table",
                           "xl/tables/table1.xml")
  let sheetXml = partText(path, "xl/worksheets/sheet1.xml")
  doAssert sheetXml.find("<legacyDrawing") < sheetXml.find("<tableParts")

  let reader = openReader(path)
  try:
    let sheet = reader.sheet(0)
    doAssert sheet.comments.len == comments.len
    doAssert sheet.tables.len == 1
    doAssert sheet.tables[0].name == "Notes"
  finally:
    reader.close()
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
  testWriterParity(root)
  testWriterValidation(root)
  testCoexistenceWithTables(root)
  testLegacyNotePreservation(root)
  echo "tests/unit/tcomments.nim: OK"
