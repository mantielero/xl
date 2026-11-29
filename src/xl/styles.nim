#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Lossless access to workbook styles and theme colors (Phase 5.1a).
##
## This module works on the small XML parts of an existing package. It exposes
## `cellXfs`, `cellStyleXfs`, named cell styles, differential formats (`dxfs`),
## indexed colors and the theme color scheme. Unmodified subtrees are copied
## verbatim by the span-based DOM, and `saveStyles` asks the OPC layer to replace
## only the parts that were actually edited.
##
## runnableExamples:
##   import std/os
##   let path = getTempDir() / "xl-styles-example.xlsx"
##   copyFile("tests/fixtures/openpyxl/sample.xlsx", path)
##   var document = openStylesDocument(path)
##   doAssert document.cellXfCount > 0
##   doAssert document.themeColors.len > 0
##   closeStyles(document)
##   removeFile(path)

import std/strutils
import ./legacy
import ./opc
import ./xmlio/spandom

type
  XlStylesError* = object of CatchableError
    ## Raised for malformed style or theme parts.

  XlStylesDocument* = ref object
    ## Editable view of `xl/styles.xml` and the workbook theme part.
    package: XlOpcPackage
    path: string
    themePath: string
    stylesDoc: XlXmlSpanDom
    themeDoc: XlXmlSpanDom
    stylesDirty: bool
    themeDirty: bool

  XlXfInfo* = object
    ## One record from `<cellXfs>` or `<cellStyleXfs>`.
    index*: int
      ## Zero-based position in the table.
    numFmtId*: int
    fontId*: int
    fillId*: int
    borderId*: int
    xfId*: int
    raw*: string
      ## Original XML of the record.

  XlNamedStyle* = object
    ## One record from `<cellStyles>`.
    name*: string
    xfId*: int
    builtinId*: int
    raw*: string

  XlIndexedColor* = object
    ## One ARGB value from `<colors><indexedColors>`.
    index*: int
    rgb*: string

  XlThemeColor* = object
    ## One color from the theme's `<a:clrScheme>`.
    name*: string
      ## `dk1`, `lt1`, `dk2`, `lt2`, `accent1`..`accent6`, `hlink`, `folHlink`.
    rgb*: string
      ## Six-digit hex value from `srgbClr/@val` or `sysClr/@lastClr`.

proc failStyles(message: string) {.noreturn.} =
  raise newException(XlStylesError, message)

proc attrInt(node: XlSpandomNode, name: string, default: int): int =
  if node == nil:
    return default
  let raw = node.attrValue(name)
  if raw.len == 0:
    return default
  try:
    parseInt(raw)
  except ValueError:
    default

proc elementChildren(node: XlSpandomNode): seq[XlSpandomNode] =
  if node == nil:
    return
  for child in node.children:
    if child.name.len > 0:
      result.add child

proc declaredCount(node: XlSpandomNode): int =
  let value = attrInt(node, "count", -1)
  if value >= 0:
    value
  else:
    elementChildren(node).len

proc prefixOf(name: string): string =
  let colon = name.find(':')
  if colon >= 0: name[0 .. colon] else: ""

proc qualified(doc: XlXmlSpanDom, localName: string): string =
  prefixOf(doc.root.name) & localName

proc detachSpandom(node: XlSpandomNode) =
  ## Make a node parsed from another document safe to insert here.
  ##
  ## Raw spans always refer to the source string of the DOM that parsed them.
  ## A detached node is serialized from its name, attributes and children
  ## instead, using the destination document's escaping rules.
  node.rawStart = -1
  node.rawEnd = -1
  node.dirty = true
  for child in node.children:
    child.detachSpandom()

proc findDescendant(node: XlSpandomNode, localName: string): XlSpandomNode =
  if node == nil:
    return nil
  for child in node.children:
    if child.localName == localName:
      return child
    let nested = child.findDescendant(localName)
    if nested != nil:
      return nested
  nil

proc insertBefore(parent: XlSpandomNode, child: XlSpandomNode,
                  beforeLocalName: string) =
  for index, existing in parent.children:
    if existing.localName == beforeLocalName:
      parent.children.insert(child, index)
      parent.dirty = true
      return
  parent.addChild(child)

proc appendElement(parent: XlSpandomNode, child: XlSpandomNode) =
  parent.children.add child
  parent.dirty = true

proc ensureContainer(doc: XlXmlSpanDom, localName: string): XlSpandomNode =
  result = doc.root.findChild(localName)
  if result == nil:
    result = newSpandomElement(qualified(doc, localName))
    insertBefore(doc.root, result, "extLst")

proc updateCount(node: XlSpandomNode, localName: string) =
  var count = 0
  for child in node.children:
    if child.localName == localName:
      inc count
  node.setAttr("count", $count)

proc normalizeArgb(value: string, theme = false): string =
  var hex = value.strip()
  if hex.startsWith("#"):
    hex = hex[1 .. ^1]
  if theme and hex.len == 8 and hex.startsWith("FF"):
    hex = hex[2 .. ^1]
  if not theme and hex.len == 6:
    hex = "FF" & hex
  if hex.len notin [6, 8]:
    failStyles("invalid color value: " & value)
  for ch in hex:
    if ch notin HexDigits:
      failStyles("invalid color value: " & value)
  result = hex.toUpperAscii()

proc themePartName(pkg: XlOpcPackage): string =
  for part in pkg.parts:
    if part.name.startsWith("xl/theme/") and part.name.endsWith(".xml"):
      return part.name
  ""

proc openStylesDocument*(path: string): XlStylesDocument =
  ## Open `path` and parse its style and theme parts without rewriting them.
  result = XlStylesDocument(package: openPackage(path), path: path)
  try:
    if not result.package.hasPart("xl/styles.xml"):
      failStyles("package has no xl/styles.xml")
    result.stylesDoc = parseSpandom(result.package.readPart("xl/styles.xml"))
    if result.stylesDoc.root.localName != "styleSheet":
      failStyles("xl/styles.xml root is not <styleSheet>")
    result.themePath = themePartName(result.package)
    if result.themePath.len > 0:
      result.themeDoc = parseSpandom(result.package.readPart(result.themePath))
      if result.themeDoc.root.localName != "theme":
        failStyles("theme root is not <theme>: " & result.themePath)
  except CatchableError:
    result.package.close()
    raise

proc closeStyles*(document: XlStylesDocument) =
  ## Release the package memory mapping. Calls after this one are undefined.
  document.package.close()

proc xfTable(document: XlStylesDocument, localName: string): XlSpandomNode =
  if document.stylesDoc == nil:
    return nil
  document.stylesDoc.root.findChild(localName)

proc xfs*(document: XlStylesDocument, named = false): seq[XlXfInfo] =
  ## Return `cellXfs` records, or `cellStyleXfs` records when `named` is true.
  let table = if named: document.xfTable("cellStyleXfs")
              else: document.xfTable("cellXfs")
  for index, node in elementChildren(table):
    if node.localName != "xf":
      continue
    result.add XlXfInfo(
      index: index,
      numFmtId: attrInt(node, "numFmtId", 0),
      fontId: attrInt(node, "fontId", 0),
      fillId: attrInt(node, "fillId", 0),
      borderId: attrInt(node, "borderId", 0),
      xfId: attrInt(node, "xfId", 0),
      raw: document.stylesDoc.serializeNode(node))

proc cellXfCount*(document: XlStylesDocument): int =
  ## Number of `<cellXfs>` records, including the default record.
  declaredCount(document.xfTable("cellXfs"))

proc cellStyleXfCount*(document: XlStylesDocument): int =
  ## Number of `<cellStyleXfs>` records.
  declaredCount(document.xfTable("cellStyleXfs"))

proc numFmtCount*(document: XlStylesDocument): int =
  ## Number of custom number formats.
  declaredCount(document.stylesDoc.root.findChild("numFmts"))

proc fontCount*(document: XlStylesDocument): int =
  ## Number of font records.
  declaredCount(document.stylesDoc.root.findChild("fonts"))

proc fillCount*(document: XlStylesDocument): int =
  ## Number of fill records.
  declaredCount(document.stylesDoc.root.findChild("fills"))

proc borderCount*(document: XlStylesDocument): int =
  ## Number of border records.
  declaredCount(document.stylesDoc.root.findChild("borders"))

proc namedStyles*(document: XlStylesDocument): seq[XlNamedStyle] =
  ## Named cell styles declared in `<cellStyles>`.
  let table = document.stylesDoc.root.findChild("cellStyles")
  for node in elementChildren(table):
    if node.localName != "cellStyle":
      continue
    result.add XlNamedStyle(
      name: node.attrValue("name"),
      xfId: attrInt(node, "xfId", 0),
      builtinId: attrInt(node, "builtinId", -1),
      raw: document.stylesDoc.serializeNode(node))

proc dxfs*(document: XlStylesDocument): seq[string] =
  ## Raw `<dxf>` records used by conditional formatting.
  let table = document.stylesDoc.root.findChild("dxfs")
  for node in elementChildren(table):
    if node.localName == "dxf":
      result.add document.stylesDoc.serializeNode(node)

proc dxfCount*(document: XlStylesDocument): int =
  ## Number of differential formats.
  declaredCount(document.stylesDoc.root.findChild("dxfs"))

proc indexedColors*(document: XlStylesDocument): seq[XlIndexedColor] =
  ## ARGB colors from `<colors><indexedColors>`.
  let colors = document.stylesDoc.root.findChild("colors")
  let table = if colors == nil: nil else: colors.findChild("indexedColors")
  for index, node in elementChildren(table):
    if node.localName != "rgbColor":
      continue
    let raw = node.attrValue("rgb")
    if raw.len > 0:
      result.add XlIndexedColor(index: index, rgb: normalizeArgb(raw))

proc themeColors*(document: XlStylesDocument): seq[XlThemeColor] =
  ## Colors from the workbook theme's color scheme.
  if document.themeDoc == nil:
    return
  let scheme = document.themeDoc.root.findDescendant("clrScheme")
  for child in elementChildren(scheme):
    var rgb = ""
    let direct = child.findChild("srgbClr")
    if direct != nil:
      rgb = direct.attrValue("val")
    else:
      let system = child.findChild("sysClr")
      if system != nil:
        rgb = system.attrValue("lastClr")
    if rgb.len > 0:
      result.add XlThemeColor(name: child.localName,
                              rgb: normalizeArgb(rgb, theme = true))

proc addNamedStyle*(document: XlStylesDocument, name: string, xfId: int,
                    builtinId = -1) =
  ## Append a named cell style pointing at `xfId` in `cellStyleXfs`.
  if name.len == 0:
    failStyles("named style needs a non-empty name")
  let table = ensureContainer(document.stylesDoc, "cellStyles")
  let child = newSpandomElement(qualified(document.stylesDoc, "cellStyle"))
  child.setAttr("name", name)
  child.setAttr("xfId", $xfId)
  if builtinId >= 0:
    child.setAttr("builtinId", $builtinId)
  appendElement(table, child)
  updateCount(table, "cellStyle")
  document.stylesDirty = true

proc addDxf*(document: XlStylesDocument, xml: string) =
  ## Append one raw `<dxf>` record, preserving its XML bytes.
  let fragment = parseSpandom(xml)
  if fragment.root.localName != "dxf":
    failStyles("expected a <dxf> fragment")
  fragment.root.detachSpandom()
  let table = ensureContainer(document.stylesDoc, "dxfs")
  appendElement(table, fragment.root)
  updateCount(table, "dxf")
  document.stylesDirty = true

proc setIndexedColors*(document: XlStylesDocument,
                       colors: openArray[string]) =
  ## Replace the indexed color palette with ARGB values.
  let colorsNode = ensureContainer(document.stylesDoc, "colors")
  var table = colorsNode.findChild("indexedColors")
  if table == nil:
    table = newSpandomElement(qualified(document.stylesDoc, "indexedColors"))
    appendElement(colorsNode, table)
  else:
    table.children.setLen(0)
    table.dirty = true
  for value in colors:
    let child = newSpandomElement(qualified(document.stylesDoc, "rgbColor"))
    child.setAttr("rgb", normalizeArgb(value))
    appendElement(table, child)
  document.stylesDirty = true

proc setThemeColors*(document: XlStylesDocument,
                     colors: openArray[tuple[name, rgb: string]]) =
  ## Replace selected theme color slots while preserving other theme XML.
  if document.themeDoc == nil:
    failStyles("package has no theme part")
  let scheme = document.themeDoc.root.findDescendant("clrScheme")
  if scheme == nil:
    failStyles("theme has no <clrScheme>")
  for item in colors:
    let value = normalizeArgb(item.rgb, theme = true)
    var slot: XlSpandomNode = nil
    for child in scheme.children:
      if child.localName == item.name:
        slot = child
        break
    if slot == nil:
      slot = newSpandomElement(prefixOf(scheme.name) & item.name)
      appendElement(scheme, slot)
    let direct = slot.findChild("srgbClr")
    let system = slot.findChild("sysClr")
    let colorNode = if direct != nil: direct else: system
    if colorNode == nil:
      let added = newSpandomElement(prefixOf(scheme.name) & "srgbClr")
      added.setAttr("val", value)
      appendElement(slot, added)
    elif direct != nil:
      direct.setAttr("val", value)
    else:
      # `sysClr/@lastClr` is the concrete color; keep `@val` as the system name.
      system.setAttr("lastClr", value)
    slot.dirty = true
  scheme.dirty = true
  document.themeDirty = true

proc saveStyles*(document: XlStylesDocument) =
  ## Write dirty style and theme parts back to the package and reload it.
  if document.stylesDirty:
    document.package.markDirty("xl/styles.xml", document.stylesDoc.serialize())
  if document.themeDirty and document.themePath.len > 0:
    document.package.markDirty(document.themePath, document.themeDoc.serialize())
  document.package.save(document.path)
  document.stylesDirty = false
  document.themeDirty = false
