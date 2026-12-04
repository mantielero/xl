#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Worksheet XML load/serialize for the editor.
##
## A worksheet part is split at its `<sheetData>` element. Everything before and
## after it (sheet properties, views, columns, merges, validations, tables,
## drawing links, extensions, ...) is preserved **verbatim**, so editing cell
## data never loses or reorders unknown content. Only the `<sheetData>` body is
## parsed into an `XlSheetModel` and regenerated from it.
##
## Byte-identity of an untouched workbook is guaranteed upstream by the OPC
## layer: a sheet part is only rewritten when the editor marks it dirty.

import std/strutils
import ../core/refs
import ../xmlio/tokenizer
import ../writer/numbers
import ./model

export model

type
  XlSheetDocument* = object
    ## A worksheet part split into its preserved frame and parsed cell data.
    prefix*: string
      ## Raw bytes up to and including the `<sheetData ...>` opening tag.
    suffix*: string
      ## Raw bytes from `</sheetData>` to the end of the part.
    model*: XlSheetModel
      ## Parsed cell data.
    hasSheetData*: bool
      ## Whether the part contained a `<sheetData>` element.

# ----------------------------------------------------------------------------
# Attribute helpers
# ----------------------------------------------------------------------------

proc sliceEquals(slice: XlSlice, value: string): bool {.inline.} =
  if slice.len != value.len:
    return false
  for i in 0 ..< value.len:
    if slice.data[i] != byte(value[i]):
      return false
  true

proc localIs(token: XlXmlToken, name: string): bool {.inline.} =
  sliceEquals(token.localName, name)

proc attrString(token: XlXmlToken, name: string): string =
  for attr in token.attrs:
    if sliceEquals(attr.localName, name):
      return attr.value.sliceString
  ""

proc attrInt(token: XlXmlToken, name: string, default: int): int =
  let value = token.attrString(name)
  if value.len == 0:
    return default
  try:
    parseInt(value)
  except ValueError:
    default

proc parseFloatOrZero(value: string): float =
  if value.len == 0:
    return 0.0
  try:
    parseFloat(value)
  except ValueError:
    0.0

proc parseIntOrMinus1(value: string): int =
  if value.len == 0:
    return -1
  try:
    parseInt(value)
  except ValueError:
    -1

proc parseA1(value: string): tuple[row, col: int] =
  ## Minimal A1 parser for cell `r` attributes (`C5` -> row 4, col 2).
  var i = 0
  var col = 0
  while i < value.len and value[i] in {'A'..'Z', 'a'..'z'}:
    col = col * 26 + (ord(value[i].toUpperAscii) - ord('A') + 1)
    inc i
  var row = 0
  while i < value.len and value[i] in {'0'..'9'}:
    row = row * 10 + (ord(value[i]) - ord('0'))
    inc i
  (row - 1, col - 1)

# ----------------------------------------------------------------------------
# Splitting the part frame
# ----------------------------------------------------------------------------

proc findSheetDataOpen(xml: string): int =
  ## Byte offset of the `<prefix:sheetData` opening tag, or -1.
  var i = 0
  while true:
    let p = xml.find("sheetData", i)
    if p < 0:
      return -1
    var start = p
    while start > 0 and xml[start - 1] != '<':
      dec start
    if start > 0 and start - 1 >= 0 and xml[start - 1] == '<':
      if xml[start] != '/':
        return start - 1
    i = p + "sheetData".len
  -1

proc findCloseTag(xml: string, startAt: int): int =
  ## Byte offset of the matching `</...sheetData>` closing tag, or -1.
  var i = startAt
  while true:
    let p = xml.find("</", i)
    if p < 0:
      return -1
    let tagEnd = xml.find('>', p)
    if tagEnd < 0:
      return -1
    let name = xml[p + 2 ..< tagEnd]
    if name == "sheetData" or name.endsWith(":sheetData"):
      return p
    i = tagEnd + 1
  -1

proc splitSheetData*(xml: string):
    tuple[prefix, body, suffix: string, ok: bool] =
  ## Split `xml` at `<sheetData>`; `body` excludes the tags.
  let open = findSheetDataOpen(xml)
  if open < 0:
    return (xml, "", "", false)
  let openEnd = xml.find('>', open)
  if openEnd < 0:
    return (xml, "", "", false)
  if xml[openEnd - 1] == '/':
    return (xml[0 .. openEnd], "", xml[openEnd + 1 .. ^1], true)
  let close = findCloseTag(xml, openEnd + 1)
  if close < 0:
    return (xml, "", "", false)
  let closeEnd = xml.find('>', close)
  (xml[0 .. openEnd], xml[openEnd + 1 ..< close], xml[closeEnd + 1 .. ^1], true)

# ----------------------------------------------------------------------------
# Parsing `<sheetData>`
# ----------------------------------------------------------------------------

proc parseBody(body: string, model: XlSheetModel) =
  var tok = newXmlTokenizer()
  tok.addChunk(body, final = true)
  var
    row = 0
    nextRow = 0
    col = -1
    lastCol = -1
    inCell = false
    inValue = false
    inFormula = false
    inInline = false
    cellKind = xckNumber
    cellStyle = 0
    cellRef = ""
    numberText = ""
    formulaText = ""
    formulaArray = false
    formulaRef = ""
    dynamic = false
    inlineText = ""

  while true:
    let token = tok.next()
    case token.kind
    of xtEof:
      break
    of xtNeedMore:
      continue
    of xtStart:
      if token.localIs("row"):
        row = token.attrInt("r", nextRow + 1) - 1
        if row < 0:
          row = nextRow
        nextRow = row + 1
        lastCol = -1
      elif token.localIs("c"):
        inCell = true
        let cellType = token.attrString("t")
        cellStyle = token.attrInt("s", 0)
        cellRef = token.attrString("r")
        if cellRef.len > 0:
          col = parseA1(cellRef).col
        else:
          col = lastCol + 1
        lastCol = col
        cellKind =
          case cellType
          of "s": xckSharedString
          of "inlineStr": xckInlineString
          of "b": xckBoolean
          of "e": xckError
          else: xckNumber
        numberText = ""
        formulaText = ""
        formulaArray = false
        formulaRef = ""
        dynamic = token.attrString("cm") == "1"
        inlineText = ""
      elif inCell and token.localIs("f"):
        inFormula = true
        formulaText = ""
        formulaArray = token.attrString("t") == "array"
        formulaRef = token.attrString("ref")
      elif inCell and token.localIs("v"):
        inValue = true
        numberText = ""
      elif inCell and token.localIs("is"):
        inInline = true
    of xtText, xtCData:
      if inValue:
        numberText.add token.text.sliceString
      elif inFormula:
        formulaText.add token.text.sliceString
      elif inInline:
        inlineText.add token.text.sliceString
    of xtEnd:
      if token.localIs("v"):
        inValue = false
      elif token.localIs("f"):
        inFormula = false
      elif token.localIs("is"):
        inInline = false
      elif token.localIs("c") and inCell:
        inCell = false
        var value = XlCellValue(kind: cellKind, style: cellStyle, stringIndex: -1)
        case cellKind
        of xckSharedString:
          value.stringIndex = parseIntOrMinus1(numberText)
        of xckNumber:
          value.number = parseFloatOrZero(numberText)
        of xckBoolean:
          value.boolean = numberText == "1"
        of xckInlineString:
          value.text = inlineText
        of xckError:
          value.text = numberText
        of xckDate, xckEmpty:
          discard
        value.formula = formulaText
        value.formulaArray = formulaArray
        value.formulaRef = formulaRef
        value.dynamicArray = dynamic
        model.setCell(row, col, value)
    else:
      discard

# ----------------------------------------------------------------------------
# Load
# ----------------------------------------------------------------------------

proc parseSheetXml*(xml: string): XlSheetDocument =
  ## Parse a worksheet part into its frame and cell model.
  let (prefix, body, suffix, ok) = splitSheetData(xml)
  result.prefix = prefix
  result.suffix = suffix
  result.hasSheetData = ok
  result.model = newSheetModel()
  if ok and body.len > 0:
    parseBody(body, result.model)

# ----------------------------------------------------------------------------
# Serialization
# ----------------------------------------------------------------------------

proc escapeText(result: var string, value: string) =
  for c in value:
    case c
    of '&': result.add "&amp;"
    of '<': result.add "&lt;"
    of '>': result.add "&gt;"
    else: result.add c

proc escapeAttr(result: var string, value: string) =
  for c in value:
    case c
    of '&': result.add "&amp;"
    of '<': result.add "&lt;"
    of '>': result.add "&gt;"
    of '"': result.add "&quot;"
    else: result.add c

proc serializeBody*(model: XlSheetModel): string =
  ## Serialize `model` as a `<sheetData>` body, rebuilt from scratch.
  var rowIndex = -1
  var open = false
  for row, col, cell in model.allCells:
    if row != rowIndex:
      if open:
        result.add "</row>"
      result.add "<row r=\""
      result.add $(row + 1)
      result.add "\">"
      rowIndex = row
      open = true
    result.add "<c r=\""
    result.add cellRef((row, col))
    result.add '"'
    if cell.style > 0:
      result.add " s=\""
      result.add $cell.style
      result.add '"'
    case cell.kind
    of xckSharedString:
      result.add " t=\"s\""
    of xckInlineString:
      result.add " t=\"inlineStr\""
    of xckBoolean:
      result.add " t=\"b\""
    of xckError:
      result.add " t=\"e\""
    else:
      discard
    if cell.dynamicArray:
      result.add " cm=\"1\""
    result.add ">"
    if cell.formula.len > 0:
      result.add "<f"
      if cell.formulaArray:
        result.add " t=\"array\""
        if cell.formulaRef.len > 0:
          result.add " ref=\""
          result.escapeAttr(cell.formulaRef)
          result.add '"'
      result.add ">"
      result.escapeText(cell.formula)
      result.add "</f>"
    case cell.kind
    of xckSharedString:
      result.add "<v>"
      result.add $cell.stringIndex
      result.add "</v>"
    of xckInlineString:
      result.add "<is><t"
      if cell.text.len > 0 and cell.text[0] in {' ', '\t', '\n'}:
        result.add " xml:space=\"preserve\""
      result.add ">"
      result.escapeText(cell.text)
      result.add "</t></is>"
    of xckBoolean:
      result.add "<v>"
      result.add(if cell.boolean: "1" else: "0")
      result.add "</v>"
    of xckError:
      result.add "<v>"
      result.escapeText(cell.text)
      result.add "</v>"
    of xckNumber, xckDate:
      result.add "<v>"
      # Excel writes integral values without a decimal point ("1", not "1.0").
      if cell.number == cell.number.int.float and
         abs(cell.number) < 1e15:
        result.add formatInteger(cell.number.int64)
      else:
        result.appendNumber(cell.number)
      result.add "</v>"
    of xckEmpty:
      discard
    result.add "</c>"
  if open:
    result.add "</row>"

proc serialize*(doc: XlSheetDocument): string =
  ## Reassemble the worksheet: preserved prefix + rebuilt `<sheetData>` + suffix.
  if not doc.hasSheetData:
    return doc.prefix & doc.suffix
  result = doc.prefix
  result.add serializeBody(doc.model)
  result.add "</sheetData>"
  # `suffix` already starts after `</sheetData>`, so append it verbatim.
  result.add doc.suffix
