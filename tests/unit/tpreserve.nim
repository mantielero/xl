## Unit tests for Phase 5.8 preserve-only features.
##
## A legacy cell edit must keep opaque OPC parts byte for byte: external links,
## macro projects, pivot caches, slicers, controls and embedded objects. Parts
## that the licensed corpus does not provide are synthesised at test time.

import std/[os, strutils]
import ../../xl
import ../../src/xl/opc
import ../../src/xl/xmlio/spandom
import ../../src/xl/zipio
import ../../src/xl/zipwriter

const
  ExternalLinkFixture = "tests/fixtures/calamine/errors.xlsx"
  EmptyFixture = "tests/fixtures/calamine/empty_sheet.xlsx"
  ChartFixture = "tests/fixtures/openpyxl/sample.xlsx"
  MacroBytes = "\x00\x01\x02PK\x03\x04vba\x00project\xff"
  SyntheticMacroRelsXml = """<Relationship Id="rIdMacro" Type="http://schemas.microsoft.com/office/2006/relationships/vbaProject" Target="vbaProject.bin"/>"""
  SyntheticMacroContentType = """<Override PartName="/xl/vbaProject.bin" ContentType="application/vnd.ms-office.vbaProject"/>"""
  SyntheticBinDefault = """<Default Extension="bin" ContentType="application/vnd.ms-office.vbaProject"/>"""

proc repoRoot(): string =
  result = currentSourcePath().splitPath.head / ".." / ".."
  normalizePath(result)

proc tempPath(name: string): string =
  let suffix = if name.endsWith(".xlsx") or name.endsWith(".xlsm"): "" else: ".xlsx"
  getTempDir() / "xl-preserve-" & name & suffix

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

proc editAndSave(source, path: string) =
  var workbook = xl.load(source)
  workbook.sheet(0).cell("A1").value = "Changed"
  workbook.save(path)

proc testExternalLinks(root: string) =
  let source = root / ExternalLinkFixture
  let parts = @["xl/externalLinks/externalLink1.xml",
                "xl/externalLinks/_rels/externalLink1.xml.rels"]
  var before: seq[string] = @[]
  for part in parts:
    before.add partText(source, part)

  let path = tempPath("external-links")
  editAndSave(source, path)
  for i, part in parts:
    doAssert partText(path, part) == before[i], "changed part: " & part
  doAssert hasRelationshipSuffix(path, "xl/workbook.xml", "/externalLink",
    "xl/externalLinks/externalLink1.xml")
  doAssert partContentType(path, "xl/externalLinks/externalLink1.xml") ==
    partContentType(source, "xl/externalLinks/externalLink1.xml")
  let reader = openReader(path)
  defer: reader.close()
  doAssert reader.sheet(0).name.len > 0
  removeFile(path)

proc makeMacroSource(root: string): string =
  ## Add a binary VBA project, relationship and content types to a licensed file.
  let source = root / EmptyFixture
  result = tempPath("macro-source.xlsm")
  let zip = openZip(source)
  defer: zip.close()
  var writer = openZipWriter(result)
  for entry in zip.entries:
    if entry.kind != zkFile: continue
    var content = zip.readEntry(entry.name)
    case entry.name
    of "xl/_rels/workbook.xml.rels":
      doAssert content.find("</Relationships>") > 0
      content = content.replace("</Relationships>",
        SyntheticMacroRelsXml & "</Relationships>")
    of "[Content_Types].xml":
      doAssert content.find("</Types>") > 0
      content = content.replace("</Types>",
        SyntheticBinDefault & SyntheticMacroContentType & "</Types>")
    else: discard
    writer.addEntry(entry.name, content, stored = true)
  writer.addEntry("xl/vbaProject.bin", MacroBytes, stored = true)
  writer.close()

proc workbookContentType(path: string): string =
  partContentType(path, "xl/workbook.xml")

proc testMacros(root: string) =
  let source = makeMacroSource(root)
  doAssert workbookContentType(source).contains("sheet.main+xml")
  let path = tempPath("macros.xlsm")
  editAndSave(source, path)
  doAssert partText(path, "xl/vbaProject.bin") == MacroBytes
  doAssert hasRelationshipSuffix(path, "xl/workbook.xml", "/vbaProject",
    "xl/vbaProject.bin")
  doAssert partContentType(path, "xl/vbaProject.bin") ==
    partContentType(source, "xl/vbaProject.bin")
  doAssert workbookContentType(path).contains("macroEnabled.main+xml")
  let plain = tempPath("saved-plain")
  var workbook = xl.load(source)
  workbook.sheet(0).cell("A1").value = "Plain"
  workbook.save(plain)
  doAssert workbookContentType(plain).contains("sheet.main+xml")
  doAssert not workbookContentType(plain).contains("macroEnabled")
  doAssert partText(plain, "xl/vbaProject.bin") == MacroBytes

  let reader = openReader(path)
  defer: reader.close()
  doAssert reader.sheet(0).name.len > 0
  removeFile(source)
  removeFile(path)
  removeFile(plain)

when isMainModule:
  let root = repoRoot()
  testExternalLinks(root)
  testMacros(root)
  echo "tests/unit/tpreserve.nim: OK"
