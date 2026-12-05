## Unit tests for Phase 5.8 preserve-only features.
##
## A cell edit must keep opaque OPC parts byte for byte: external links, macro
## projects, pivot caches, slicers, controls and embedded objects. Parts that the
## licensed corpus does not provide are synthesised at test time.

import std/[os, strutils]
import ../../src/xlsx/book/bookapi
import ../../src/xlsx/reader
import ../../src/xlsx/opc
import ../../src/xlsx/xmlio/spandom
import ../../src/xlsx/zipio
import ../../src/xlsx/zipwriter

const
  ExternalLinkFixture = "tests/fixtures/calamine/errors.xlsx"
  EmptyFixture = "tests/fixtures/calamine/empty_sheet.xlsx"
  ChartFixture = "tests/fixtures/openpyxl/sample.xlsx"
  MacroBytes = "\x00\x01\x02PK\x03\x04vba\x00project\xff"
  SyntheticMacroRelsXml = """<Relationship Id="rIdMacro" Type="http://schemas.microsoft.com/office/2006/relationships/vbaProject" Target="vbaProject.bin"/>"""
  SyntheticMacroContentType = """<Override PartName="/xl/vbaProject.bin" ContentType="application/vnd.ms-office.vbaProject"/>"""
  SyntheticBinDefault = """<Default Extension="bin" ContentType="application/vnd.ms-office.vbaProject"/>"""
  PivotTableXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><pivotTableDefinition xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" name="Pivot1" cacheId="1"><location ref="A1:B2" firstHeaderRow="1" firstDataRow="1" firstDataCol="1"/><pivotFields count="0"/><rowFields count="0"/><dataFields count="0"/></pivotTableDefinition>"""
  PivotCacheDefinitionXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><pivotCacheDefinition xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" refreshOnLoad="0" recordCount="0"><cacheSource type="worksheet"><worksheetSource ref="A1:B5" sheet="Sheet1"/></cacheSource><cacheFields count="0"/></pivotCacheDefinition>"""
  PivotCacheRecordsXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><pivotCacheRecords xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="0"/>"""
  PivotTableRelsXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/pivotCacheDefinition" Target="../pivotCache/pivotCacheDefinition1.xml"/></Relationships>"""
  PivotCacheRelsXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/pivotCacheRecords" Target="pivotCacheRecords1.xml"/></Relationships>"""
  PivotWorksheetRel = """<Relationship Id="rIdPivot" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/pivotTable" Target="../pivotTables/pivotTable1.xml"/>"""
  PivotWorkbookRel = """<Relationship Id="rIdPivotCache" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/pivotCacheDefinition" Target="pivotCache/pivotCacheDefinition1.xml"/>"""
  PivotTypesXml = """<Override PartName="/xl/pivotTables/pivotTable1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.pivotTable+xml"/><Override PartName="/xl/pivotCache/pivotCacheDefinition1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.pivotCacheDefinition+xml"/><Override PartName="/xl/pivotCache/pivotCacheRecords1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.pivotCacheRecords+xml"/>"""
  SlicerCacheXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><slicerCache xmlns="http://schemas.microsoft.com/office/spreadsheetml/2009/9/main" name="Region" slicerCacheType="slicer"/>"""
  SlicerXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><slicer xmlns="http://schemas.microsoft.com/office/spreadsheetml/2009/9/main" name="Region"><extLst/></slicer>"""
  SlicerCacheRelsXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.microsoft.com/office/2007/relationships/slicer" Target="../slicers/slicer1.xml"/></Relationships>"""
  SlicerWorksheetRel = """<Relationship Id="rIdSlicer" Type="http://schemas.microsoft.com/office/2007/relationships/slicer" Target="../slicers/slicer1.xml"/>"""
  SlicerWorkbookRel = """<Relationship Id="rIdSlicerCache" Type="http://schemas.microsoft.com/office/2007/relationships/slicerCache" Target="slicerCaches/slicerCache1.xml"/>"""
  ControlPropXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?><controlPr xmlns="http://schemas.microsoft.com/office/spreadsheetml/2009/9/main" macro=""/>"""
  ControlWorksheetRel = """<Relationship Id="rIdControl" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/ctrlProp" Target="../ctrlProps/ctrlProp1.xml"/>"""
  ActiveXBytes = "\x00\x01activex\xff"
  ActiveXWorksheetRel = """<Relationship Id="rIdActiveX" Type="http://schemas.microsoft.com/office/2006/relationships/activeXControlBinary" Target="../activeX/activeX1.bin"/>"""
  OleBytes = "\x00\x01oleobject\xff"
  OleDrawingRel = """<Relationship Id="rIdOle" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/oleObject" Target="../embeddings/oleObject1.bin"/>"""
  ExtraTypesXml = """<Default Extension="bin" ContentType="application/vnd.ms-office.activeX"/><Override PartName="/xl/ctrlProps/ctrlProp1.xml" ContentType="application/vnd.ms-office.controlProperties"/><Override PartName="/xl/slicers/slicer1.xml" ContentType="application/vnd.ms-excel.slicer+xml"/><Override PartName="/xl/slicerCaches/slicerCache1.xml" ContentType="application/vnd.ms-excel.slicerCache+xml"/>"""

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
  var workbook = openWorkbook(source)
  workbook.active["A1"] = "Changed"
  workbook.save(path)
  workbook.close()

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
  # A workbook that still carries a VBA project must use the macro-enabled main
  # type regardless of the output extension, so the package stays valid.
  let plain = tempPath("saved-plain")
  var workbook = openWorkbook(source)
  workbook.active["A1"] = "Plain"
  workbook.save(plain)
  workbook.close()
  doAssert workbookContentType(plain).contains("macroEnabled.main+xml")
  doAssert partText(plain, "xl/vbaProject.bin") == MacroBytes

  let reader = openReader(path)
  defer: reader.close()
  doAssert reader.sheet(0).name.len > 0
  removeFile(source)
  removeFile(path)
  removeFile(plain)

proc makePivotSource(root: string): string =
  ## Add a complete pivot table/cache chain to the licensed empty workbook.
  let source = root / EmptyFixture
  result = tempPath("pivot-source")
  let zip = openZip(source)
  defer: zip.close()
  var writer = openZipWriter(result)
  for entry in zip.entries:
    if entry.kind != zkFile: continue
    var content = zip.readEntry(entry.name)
    case entry.name
    of "xl/worksheets/_rels/sheet1.xml.rels":
      content = content.replace("</Relationships>",
        PivotWorksheetRel & "</Relationships>")
    of "xl/_rels/workbook.xml.rels":
      content = content.replace("</Relationships>",
        PivotWorkbookRel & "</Relationships>")
    of "[Content_Types].xml":
      content = content.replace("</Types>", PivotTypesXml & "</Types>")
    else: discard
    writer.addEntry(entry.name, content, stored = true)
  writer.addEntry("xl/pivotTables/pivotTable1.xml", PivotTableXml, stored = true)
  writer.addEntry("xl/pivotTables/_rels/pivotTable1.xml.rels",
                  PivotTableRelsXml, stored = true)
  writer.addEntry("xl/pivotCache/pivotCacheDefinition1.xml",
                  PivotCacheDefinitionXml, stored = true)
  writer.addEntry("xl/pivotCache/_rels/pivotCacheDefinition1.xml.rels",
                  PivotCacheRelsXml, stored = true)
  writer.addEntry("xl/pivotCache/pivotCacheRecords1.xml",
                  PivotCacheRecordsXml, stored = true)
  writer.close()

proc testPivots(root: string) =
  let source = makePivotSource(root)
  let parts = @["xl/pivotTables/pivotTable1.xml",
                "xl/pivotTables/_rels/pivotTable1.xml.rels",
                "xl/pivotCache/pivotCacheDefinition1.xml",
                "xl/pivotCache/_rels/pivotCacheDefinition1.xml.rels",
                "xl/pivotCache/pivotCacheRecords1.xml"]
  var before: seq[string] = @[]
  for part in parts:
    before.add partText(source, part)

  let path = tempPath("pivots")
  editAndSave(source, path)
  for i, part in parts:
    doAssert partText(path, part) == before[i], "changed part: " & part
  doAssert hasRelationshipSuffix(path, "xl/worksheets/sheet1.xml", "/pivotTable",
    "xl/pivotTables/pivotTable1.xml")
  doAssert hasRelationshipSuffix(path, "xl/workbook.xml",
    "/pivotCacheDefinition", "xl/pivotCache/pivotCacheDefinition1.xml")
  doAssert hasRelationshipSuffix(path, "xl/pivotTables/pivotTable1.xml",
    "/pivotCacheDefinition", "xl/pivotCache/pivotCacheDefinition1.xml")
  doAssert hasRelationshipSuffix(path, "xl/pivotCache/pivotCacheDefinition1.xml",
    "/pivotCacheRecords", "xl/pivotCache/pivotCacheRecords1.xml")
  for part in parts:
    if part.endsWith(".xml") and not part.contains("_rels"):
      doAssert partContentType(path, part) == partContentType(source, part)
  let reader = openReader(path)
  defer: reader.close()
  doAssert reader.sheet(0).name.len > 0
  removeFile(source)
  removeFile(path)

proc makeObjectSource(root: string): string =
  ## Add slicers, form controls, ActiveX and OLE objects to a licensed file.
  let source = root / EmptyFixture
  result = tempPath("objects-source")
  let zip = openZip(source)
  defer: zip.close()
  var writer = openZipWriter(result)
  for entry in zip.entries:
    if entry.kind != zkFile: continue
    var content = zip.readEntry(entry.name)
    case entry.name
    of "xl/worksheets/_rels/sheet1.xml.rels":
      content = content.replace("</Relationships>", SlicerWorksheetRel &
        ControlWorksheetRel & ActiveXWorksheetRel & "</Relationships>")
    of "xl/_rels/workbook.xml.rels":
      content = content.replace("</Relationships>", SlicerWorkbookRel &
        "</Relationships>")
    of "[Content_Types].xml":
      content = content.replace("</Types>", ExtraTypesXml & "</Types>")
    else: discard
    writer.addEntry(entry.name, content, stored = true)
  writer.addEntry("xl/slicers/slicer1.xml", SlicerXml, stored = true)
  writer.addEntry("xl/slicerCaches/slicerCache1.xml", SlicerCacheXml,
                  stored = true)
  writer.addEntry("xl/slicerCaches/_rels/slicerCache1.xml.rels",
                  SlicerCacheRelsXml, stored = true)
  writer.addEntry("xl/ctrlProps/ctrlProp1.xml", ControlPropXml, stored = true)
  writer.addEntry("xl/activeX/activeX1.bin", ActiveXBytes, stored = true)
  writer.addEntry("xl/embeddings/oleObject1.bin", OleBytes, stored = true)
  writer.addEntry("xl/drawings/_rels/drawing1.xml.rels",
    "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>" &
    "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">" &
    OleDrawingRel & "</Relationships>", stored = true)
  writer.close()

proc testOpaqueObjects(root: string) =
  let source = makeObjectSource(root)
  let parts = @["xl/slicers/slicer1.xml",
                "xl/slicerCaches/slicerCache1.xml",
                "xl/slicerCaches/_rels/slicerCache1.xml.rels",
                "xl/ctrlProps/ctrlProp1.xml",
                "xl/activeX/activeX1.bin",
                "xl/embeddings/oleObject1.bin",
                "xl/drawings/_rels/drawing1.xml.rels"]
  var before: seq[string] = @[]
  for part in parts:
    before.add partText(source, part)

  let path = tempPath("objects")
  editAndSave(source, path)
  for i, part in parts:
    doAssert partText(path, part) == before[i], "changed part: " & part
  doAssert hasRelationshipSuffix(path, "xl/worksheets/sheet1.xml", "/slicer",
    "xl/slicers/slicer1.xml")
  doAssert hasRelationshipSuffix(path, "xl/workbook.xml", "/slicerCache",
    "xl/slicerCaches/slicerCache1.xml")
  doAssert hasRelationshipSuffix(path, "xl/worksheets/sheet1.xml", "/ctrlProp",
    "xl/ctrlProps/ctrlProp1.xml")
  doAssert hasRelationshipSuffix(path, "xl/worksheets/sheet1.xml",
    "/activeXControlBinary", "xl/activeX/activeX1.bin")
  doAssert hasRelationshipSuffix(path, "xl/drawings/drawing1.xml", "/oleObject",
    "xl/embeddings/oleObject1.bin")
  for part in ["xl/slicers/slicer1.xml", "xl/slicerCaches/slicerCache1.xml",
               "xl/ctrlProps/ctrlProp1.xml"]:
    doAssert partContentType(path, part) == partContentType(source, part)
  let reader = openReader(path)
  defer: reader.close()
  doAssert reader.sheet(0).name.len > 0
  removeFile(source)
  removeFile(path)

when isMainModule:
  let root = repoRoot()
  testExternalLinks(root)
  testMacros(root)
  testPivots(root)
  testOpaqueObjects(root)
  echo "tests/unit/tpreserve.nim: OK"
