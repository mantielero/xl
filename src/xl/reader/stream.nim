#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Streaming worksheet reader built on the OPC and XML tokenizer layers.
##
## `openReader` opens a package without loading whole worksheets into a DOM.
## `rows` yields one row at a time with typed cells, including empty
## placeholders for gaps inside and between rows. Shared strings are resolved
## from an in-memory table in this first iteration; later tasks add lazy and
## mmap-backed modes.

import std/[strutils, tables]
import ../opc
import ../xmlio/tokenizer

const
  MaxRows = 1_048_576
  MaxCols = 16_384
  ChunkSize = 64 * 1024

type
  XlStreamCellType* = enum
    ## Typed value of a streamed cell.
    sctEmpty
    sctSharedString
    sctStr
    sctInlineStr
    sctBoolean
    sctError
    sctDate
    sctNumber

  XlStreamCell* = object
    ## One cell yielded by a streaming row.
    col*: int
      ## Zero-based column index.
    reference*: string
      ## A1 reference, or the generated reference when `r` is absent.
    kind*: XlStreamCellType
      ## Cell value type.
    value*: string
      ## Decoded value; numeric and date values keep their XML text form.
    formula*: string
      ## Formula text, if the cell has `<f>`.
    style*: int
      ## Style index, or -1 when not set.

  XlStreamRow* = object
    ## One streamed row. Missing columns are represented by `sctEmpty` cells.
    index*: int
      ## Zero-based row index.
    number*: int
      ## One-based Excel row number.
    cells*: seq[XlStreamCell]
      ## Cells from column A up to the last cell present in this row.

  XlStreamSheet* = ref object
    ## A worksheet that can be streamed.
    name*: string
    part*: string
    reader: XlReader

  XlReader* = ref object
    ## Open streaming reader. Call `close` when finished.
    pkg: XlOpcPackage
    sheets: seq[XlStreamSheet]
    sharedStrings: seq[string]

proc failStream(message: string) {.noreturn.} =
  raise newException(XlXmlFormatError, message)

proc sliceEquals(slice: XlSlice, value: string): bool {.inline.} =
  if slice.len != value.len:
    return false
  for i in 0 ..< value.len:
    if slice.data[i] != byte(value[i]):
      return false
  true

proc localIs(token: XlXmlToken, name: string): bool {.inline.} =
  sliceEquals(token.localName, name)

proc attrSlice(token: XlXmlToken, name: string): XlSlice =
  for attr in token.attrs:
    if sliceEquals(attr.localName, name):
      return attr.value
  result.data = nil
  result.len = 0

proc attrString(token: XlXmlToken, name: string): string =
  let slice = token.attrSlice(name)
  if slice.len == 0: "" else: slice.sliceString

proc attrInt(token: XlXmlToken, name: string, default: int): int =
  let value = token.attrString(name)
  if value.len == 0:
    return default
  try:
    parseInt(value)
  except ValueError:
    failStream("invalid integer attribute " & name & ": " & value)

proc `$`*(kind: XlStreamCellType): string =
  ## XML type code: `s`, `str`, `inlineStr`, `b`, `e`, `d`, `n` or the empty
  ## string for a gap cell.
  case kind
  of sctEmpty: ""
  of sctSharedString: "s"
  of sctStr: "str"
  of sctInlineStr: "inlineStr"
  of sctBoolean: "b"
  of sctError: "e"
  of sctDate: "d"
  of sctNumber: "n"

proc isEmpty*(cell: XlStreamCell): bool {.inline.} =
  ## Whether `cell` is an empty placeholder.
  cell.kind == sctEmpty

proc textValue*(cell: XlStreamCell): string {.inline.} =
  ## The decoded cell text.
  cell.value

proc numberValue*(cell: XlStreamCell): float =
  ## Parse a numeric cell value.
  try:
    parseFloat(cell.value)
  except ValueError:
    failStream("invalid number in cell " & cell.reference & ": " & cell.value)

proc boolValue*(cell: XlStreamCell): bool =
  ## Interpret a boolean cell value (`1`/`0` or `TRUE`/`FALSE`).
  case cell.value.toUpperAscii
  of "1", "TRUE": true
  of "0", "FALSE", "": false
  else: failStream("invalid boolean in cell " & cell.reference & ": " & cell.value)

proc parseCellRef(value: string): tuple[row, col: int] =
  var i = 0
  if i < value.len and value[i] == '$': inc i
  var col = 0
  while i < value.len:
    let c = value[i]
    let digit =
      if c >= 'A' and c <= 'Z': ord(c) - ord('A') + 1
      elif c >= 'a' and c <= 'z': ord(c) - ord('a') + 1
      else: break
    col = col * 26 + digit
    inc i
  if col == 0 or i >= value.len:
    failStream("invalid cell reference: " & value)
  if value[i] == '$': inc i
  let rowText = value[i .. ^1]
  if rowText.len == 0:
    failStream("invalid cell reference: " & value)
  try:
    result.row = parseInt(rowText) - 1
  except ValueError:
    failStream("invalid cell reference: " & value)
  result.col = col - 1
  if result.row < 0 or result.row >= MaxRows or
     result.col < 0 or result.col >= MaxCols:
    failStream("cell reference outside Excel limits: " & value)

proc colLetters(col: int): string =
  if col < 0 or col >= MaxCols:
    failStream("column index outside Excel limits: " & $col)
  var value = col + 1
  while value > 0:
    dec value
    result.insert($char(ord('A') + value mod 26), 0)
    value = value div 26

proc cellRef(row, col: int): string =
  colLetters(col) & $(row + 1)

proc cell*(row: XlStreamRow, col: int): XlStreamCell =
  ## Return `col` from the row or an empty placeholder when it is a gap.
  if col >= 0 and col < row.cells.len:
    row.cells[col]
  elif col >= 0 and col < MaxCols:
    XlStreamCell(col: col, reference: cellRef(row.index, col),
                 kind: sctEmpty, style: -1)
  else:
    XlStreamCell(col: col, style: -1)

proc cell*(row: XlStreamRow, reference: string): XlStreamCell =
  ## Return the cell named by an A1 reference.
  let rc = parseCellRef(reference)
  if rc.row == row.index:
    row.cell(rc.col)
  else:
    XlStreamCell(col: rc.col, reference: reference, kind: sctEmpty, style: -1)

proc parseCellKind(value: string): XlStreamCellType =
  case value
  of "", "n": sctNumber
  of "s": sctSharedString
  of "str": sctStr
  of "inlineStr": sctInlineStr
  of "b": sctBoolean
  of "e": sctError
  of "d": sctDate
  else: failStream("unsupported cell type: " & value)

proc parseWorkbookSheets(xml: string): seq[tuple[name, rid: string]] =
  var tokenizer = newXmlTokenizer()
  tokenizer.addChunk(xml, final = true)
  var inSheets = false
  while true:
    let token = tokenizer.next()
    case token.kind
    of xtEof: break
    of xtNeedMore: failStream("incomplete workbook.xml")
    of xtStart:
      if token.localIs("sheets"):
        inSheets = true
      elif inSheets and token.localIs("sheet"):
        let name = token.attrString("name")
        let rid = token.attrString("id")
        if name.len > 0 and rid.len > 0:
          result.add (name, rid)
    else:
      if token.kind == xtEnd and token.localIs("sheets"):
        inSheets = false

proc relationshipTarget(rels: seq[XlRelationship], rid, suffix: string): string =
  for rel in rels:
    if rel.id == rid and rel.mode == tmInternal and rel.kind.endsWith(suffix):
      return rel.target
  failStream("relationship " & rid & " of type " & suffix & " not found")

proc loadSharedStrings(reader: XlReader, workbookPart: string) =
  let rels = reader.pkg.relationships(workbookPart)
  var part = ""
  for rel in rels:
    if rel.mode == tmInternal and rel.kind.endsWith("/sharedStrings"):
      part = rel.target
      break
  if part.len == 0 and reader.pkg.hasPart("xl/sharedStrings.xml"):
    part = "xl/sharedStrings.xml"
  if part.len == 0 or not reader.pkg.hasPart(part):
    return

  let xml = reader.pkg.readPart(part)
  var
    tokenizer = newXmlTokenizer()
    inSi = false
    inText = false
    current = ""
  tokenizer.addChunk(xml, final = true)
  while true:
    let token = tokenizer.next()
    case token.kind
    of xtEof: break
    of xtNeedMore: failStream("incomplete sharedStrings.xml")
    of xtStart:
      if token.localIs("si"):
        inSi = true
        current = ""
      elif inSi and token.localIs("t"):
        inText = true
    of xtEnd:
      if token.localIs("t"):
        inText = false
      elif token.localIs("si"):
        reader.sharedStrings.add current
        inSi = false
    of xtText, xtCData:
      if inSi and inText:
        current.add token.text.sliceString
    else:
      discard

proc openReader*(path: string): XlReader =
  ## Open `path` for streaming reads without loading whole worksheets.
  result = XlReader()
  result.pkg = openPackage(path)
  try:
    var workbookPart = ""
    for rel in result.pkg.relationships():
      if rel.mode == tmInternal and rel.kind.endsWith("/officeDocument"):
        workbookPart = rel.target
        break
    if workbookPart.len == 0:
      if result.pkg.hasPart("xl/workbook.xml"):
        workbookPart = "xl/workbook.xml"
      else:
        failStream("workbook relationship not found")

    let
      workbookXml = result.pkg.readPart(workbookPart)
      rels = result.pkg.relationships(workbookPart)
    for item in parseWorkbookSheets(workbookXml):
      result.sheets.add XlStreamSheet(
        name: item.name,
        part: relationshipTarget(rels, item.rid, "/worksheet"),
        reader: result
      )
    result.loadSharedStrings(workbookPart)
  except CatchableError:
    result.pkg.close()
    raise

proc close*(reader: XlReader) =
  ## Release the underlying package mapping. Calls after this one are undefined.
  reader.pkg.close()

proc count*(reader: XlReader): int {.inline.} =
  ## Number of worksheets.
  reader.sheets.len

iterator sheets*(reader: XlReader): XlStreamSheet =
  ## Iterate over all worksheets in workbook order.
  for sheet in reader.sheets:
    yield sheet

iterator sheetNames*(reader: XlReader): string =
  ## Iterate over worksheet names in workbook order.
  for sheet in reader.sheets:
    yield sheet.name

proc sheet*(reader: XlReader, name: string): XlStreamSheet =
  ## Return the worksheet named `name`.
  for candidate in reader.sheets:
    if candidate.name == name:
      return candidate
  failStream("sheet not found: " & name)

proc sheet*(reader: XlReader, index: int): XlStreamSheet =
  ## Return the worksheet at `index`; negative indices count from the end.
  let normalized = if index < 0: reader.sheets.len + index else: index
  if normalized < 0 or normalized >= reader.sheets.len:
    failStream("sheet index out of range: " & $index)
  reader.sheets[normalized]

proc buildRow(index: int, cells: Table[int, XlStreamCell]): XlStreamRow =
  result.index = index
  result.number = index + 1
  var maxCol = -1
  for col in cells.keys:
    if col > maxCol:
      maxCol = col
  if maxCol >= 0:
    result.cells = newSeq[XlStreamCell](maxCol + 1)
    for col in 0 .. maxCol:
      if cells.hasKey(col):
        result.cells[col] = cells[col]
      else:
        result.cells[col] = XlStreamCell(
          col: col,
          reference: cellRef(index, col),
          kind: sctEmpty,
          style: -1
        )

proc storeCell(sheet: XlStreamSheet, cells: var Table[int, XlStreamCell],
               col: int, refText: string, kind: XlStreamCellType,
               value, formula: string, style: int) =
  var finalKind = kind
  var finalValue = value
  if value.len == 0 and formula.len == 0:
    finalKind = sctEmpty
  elif finalKind == sctSharedString:
    let index = try:
      parseInt(value)
    except ValueError:
      failStream("invalid shared string index in " & refText & ": " & value)
    if index < 0 or index >= sheet.reader.sharedStrings.len:
      failStream("shared string index out of range in " & refText & ": " & value)
    finalValue = sheet.reader.sharedStrings[index]
  cells[col] = XlStreamCell(
    col: col,
    reference: refText,
    kind: finalKind,
    value: finalValue,
    formula: formula,
    style: style
  )

iterator rows*(sheet: XlStreamSheet): XlStreamRow =
  ## Stream worksheet rows in document order.
  ##
  ## Cells hold decoded values; missing columns are `sctEmpty` placeholders.
  ## Missing row numbers produce empty rows with no cells.
  var
    stream = sheet.reader.pkg.openPartStream(sheet.part)
    tokenizer = newXmlTokenizer()
    buffer: array[ChunkSize, byte]
    inSheetData = false
    inRow = false
    inCell = false
    inValue = false
    inFormula = false
    inInline = false
    inInlineText = false
    rowIndex = 0
    nextRow = 0
    lastCol = -1
    col = 0
    refText = ""
    kind = sctNumber
    value = ""
    formula = ""
    inlineText = ""
    style = -1
    cells = initTable[int, XlStreamCell]()
    running = true

  while running:
    let got = stream.read(buffer)
    if got > 0:
      tokenizer.addChunk(buffer.toOpenArray(0, got - 1))
    else:
      tokenizer.addChunk([], final = true)

    while running:
      let token = tokenizer.next()
      case token.kind
      of xtNeedMore: break
      of xtEof: running = false
      else: discard
      if not running:
        break

      case token.kind
      of xtStart:
        if token.localIs("sheetData"):
          inSheetData = true
        elif inSheetData and token.localIs("row"):
          rowIndex = token.attrInt("r", nextRow + 1) - 1
          if rowIndex < 0 or rowIndex >= MaxRows:
            failStream("row index outside Excel limits: " & $rowIndex)
          if rowIndex > nextRow:
            for gap in nextRow ..< rowIndex:
              yield XlStreamRow(index: gap, number: gap + 1, cells: @[])
          nextRow = rowIndex + 1
          inRow = true
          cells.clear()
          lastCol = -1
        elif inRow and token.localIs("c"):
          inCell = true
          refText = token.attrString("r")
          value = ""
          formula = ""
          inlineText = ""
          style = token.attrInt("s", -1)
          kind = parseCellKind(token.attrString("t"))
          if refText.len > 0:
            col = parseCellRef(refText).col
          else:
            col = lastCol + 1
          if col < 0 or col >= MaxCols:
            failStream("column index outside Excel limits: " & $col)
          lastCol = col
        elif inCell and token.localIs("v"):
          inValue = true
          value = ""
        elif inCell and token.localIs("f"):
          inFormula = true
          formula = ""
        elif inCell and token.localIs("is"):
          inInline = true
          inlineText = ""
        elif inCell and inInline and token.localIs("t"):
          inInlineText = true
      of xtEnd:
        if token.localIs("t") and inInlineText:
          inInlineText = false
        elif token.localIs("is") and inInline:
          inInline = false
        elif token.localIs("v") and inValue:
          inValue = false
        elif token.localIs("f") and inFormula:
          inFormula = false
        elif token.localIs("c") and inCell:
          let effectiveRef = if refText.len > 0: refText else: cellRef(rowIndex, col)
          sheet.storeCell(cells, col, effectiveRef, kind,
            (if kind == sctInlineStr: inlineText else: value), formula, style)
          inCell = false
        elif token.localIs("row") and inRow:
          yield buildRow(rowIndex, cells)
          inRow = false
        elif token.localIs("sheetData"):
          inSheetData = false
      of xtText, xtCData:
        if inValue:
          value.add token.text.sliceString
        elif inFormula:
          formula.add token.text.sliceString
        elif inInlineText:
          inlineText.add token.text.sliceString
      else:
        discard

    if got == 0:
      break

  if tokenizer.next().kind == xtNeedMore:
    failStream("incomplete worksheet XML: " & sheet.part)
