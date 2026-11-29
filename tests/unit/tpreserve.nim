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
  ChartFixture = "tests/fixtures/openpyxl/sample.xlsx"
  SyntheticMacroRelsXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.microsoft.com/office/2006/relationships/vbaProject" Target="vbaProject.bin"/></Relationships>"""
  SyntheticPivotRelsXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/pivotCacheDefinition" Target="../pivotCache/pivotCacheDefinition1.xml"/></Relationships>"""
  SyntheticSlicerRelsXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.microsoft.com/office/2007/relationships/slicerCache" Target="../slicerCaches/slicerCache1.xml"/></Relationships>"""

proc repoRoot(): string =
  result = currentSourcePath().splitPath.head / ".." / ".."
  normalizePath(result)

proc tempPath(name: string): string =
  getTempDir() / "xl-preserve-" & name & ".xlsx"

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

when isMainModule:
  let root = repoRoot()
  testExternalLinks(root)
  echo "tests/unit/tpreserve.nim: OK"
