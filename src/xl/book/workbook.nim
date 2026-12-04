#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Workbook and sheet handles for the editor.
##
## Opens an OPC package, resolves the worksheet parts through the workbook
## relationships, and loads a sheet's XML lazily on first access. Saving marks
## only the sheets that were actually edited as dirty, so OPC copies every other
## part byte for byte. This module is the narrow 2c wiring (open/load/edit-reload/
## save with dirty tracking); the ergonomic API is built on top of it in phase 3.

import std/strutils
import ../opc
import ../writer/styles as writerStyles
import ./styletable
import ./sheetxml

export opc, sheetxml

type
  XlBookSheet* = ref object
    ## One worksheet of an opened workbook.
    name*: string
      ## Worksheet name from the workbook part.
    partName*: string
      ## OPC part name (`xl/worksheets/sheetN.xml`).
    rId*: string
      ## Relationship id from the workbook part.
    document*: XlSheetDocument
      ## Parsed frame and cell model (loaded lazily).
    loaded*: bool
      ## Whether `document` has been parsed.
    dirty*: bool
      ## Whether the cell model changed and the part must be rewritten.

  XlWorkbookDocument* = ref object
    ## An opened OOXML package with its worksheets.
    pkg*: XlOpcPackage
      ## The underlying OPC package (owns part bytes and relationships).
    path*: string
      ## Source path.
    sheets*: seq[XlBookSheet]
      ## Worksheets in workbook order.
    styleTable*: XlStyleTable
      ## Style registry for created workbooks (`nil` when not editable/created).
    created*: bool
      ## True when this document came from `newWorkbook` (styles are serialized).

proc sheetPartNames(pkg: XlOpcPackage): seq[tuple[name, rid: string]] =
  ## Worksheet `(name, r:id)` pairs in workbook order.
  ##
  ## Reads `<sheets>` from `xl/workbook.xml`. The name is the `name` attribute
  ## and the rid the `r:id`; the part is resolved through the relationships.
  let workbook = pkg.readPart("xl/workbook.xml")
  var i = 0
  while true:
    let p = workbook.find("<sheet ", i)
    if p < 0:
      break
    let close = workbook.find('>', p)
    if close < 0:
      break
    let tag = workbook[p .. close]
    var name = ""
    var rid = ""
    let namePos = tag.find("name=\"")
    if namePos >= 0:
      let start = namePos + "name=\"".len
      let stop = tag.find('"', start)
      if stop > start:
        name = tag[start ..< stop]
    let ridPos = tag.find(":id=\"")
    if ridPos >= 0:
      let start = ridPos + ":id=\"".len
      let stop = tag.find('"', start)
      if stop > start:
        rid = tag[start ..< stop]
    result.add (name, rid)
    i = close + 1

proc openWorkbookDocument*(path: string, password = ""): XlWorkbookDocument =
  ## Open `path` and index its worksheets (no sheet XML is parsed yet).
  result = XlWorkbookDocument(pkg: openPackage(path, password = password),
                              path: path)
  for (name, rid) in result.pkg.sheetPartNames():
    var target = ""
    for rel in result.pkg.relationships("xl/workbook.xml"):
      if rel.id == rid:
        target = rel.target
        break
    if target.len == 0:
      continue
    result.sheets.add XlBookSheet(name: name, partName: target, rId: rid)

proc close*(book: XlWorkbookDocument) =
  ## Release the underlying package.
  if book.pkg != nil:
    book.pkg.close()
    book.pkg = nil

proc ensureLoaded*(sheet: XlBookSheet, pkg: XlOpcPackage) =
  ## Parse the sheet's XML on first access.
  if sheet.loaded:
    return
  sheet.document = parseSheetXml(pkg.readPart(sheet.partName))
  sheet.loaded = true

proc sheetXml*(sheet: XlBookSheet): string =
  ## Serialize the sheet's current document.
  serialize(sheet.document)

proc markEdited*(sheet: XlBookSheet) =
  ## Record that the sheet was changed and must be rewritten on save.
  sheet.dirty = true

proc saveWorkbookDocument*(book: XlWorkbookDocument, path = "") =
  ## Save the package, rewriting only edited sheets.
  ##
  ## When `path` is empty the workbook is saved back to `book.path` (atomically,
  ## through a temporary file). Sheets marked edited are serialized and marked
  ## dirty in the OPC layer; everything else is copied byte for byte.
  for sheet in book.sheets:
    if sheet.dirty:
      book.pkg.markDirty(sheet.partName, serialize(sheet.document))
  # Created workbooks serialize their style table; opened files keep theirs.
  if book.created and book.styleTable != nil:
    book.pkg.markDirty("xl/styles.xml", writerStyles.serialize(book.styleTable.registry))
  let target = if path.len > 0: path else: book.path
  book.pkg.save(target)
  book.path = target
  for sheet in book.sheets:
    sheet.dirty = false
