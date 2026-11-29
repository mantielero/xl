#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Constant-memory worksheet writer.
##
## Rows are written in ascending order directly into a streamed ZIP entry; the
## worksheet is never held in memory as a complete string. Text cells use
## inline strings by default. The shared-strings mode appends each `<si>` to a
## temporary file and copies it into `xl/sharedStrings.xml` on close, so both
## modes keep memory bounded by one row plus a small output buffer.
## `writeSheetElement` places worksheet-level elements in ECMA-376 sequence
## order: elements before `sheetData` must be supplied before the first row,
## and elements after it are buffered and flushed on close. Numeric cells use
## shortest round-trip float formatting and an exact integer path; integers
## above 2^53 can be stored as strings when the option is enabled. An optional
## `XlWriteOptions.stylesDocument` lets a new package reuse an existing
## workbook's styles, named styles, differential formats and theme. Streamed
## parts are deflated in independent blocks compressed by a worker pool, which
## keeps output small without buffering a whole worksheet; stored output is
## available by setting `compression` to false.
##
## The writer creates a new workbook. Modifying an existing workbook stays in
## the legacy save path, which preserves parts that are not understood.

import std/[os, strutils, syncio, times]
import ../richtext
import ../styles as styleDocument
import ../zipwriter
import ./styles
import ./limits
import ./numbers
export limits
export numbers

runnableExamples:
  import std/os
  let path = getTempDir() / "xl-streaming-example.xlsx"
  var writer = openStreamingWriter(path)
  writer.setDimension("A1:B1")
  writer.writeSheetElement(sekMergeCells,
    "<mergeCells count=\"1\"><mergeCell ref=\"A1:B1\"/></mergeCells>")
  writer.writeRow(1, @[textCell("hello"), numberCell(42)])
  writer.close()
  doAssert fileExists(path)
  removeFile(path)

const
  MainNamespace = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
  RelationshipsNamespace =
    "http://schemas.openxmlformats.org/package/2006/relationships"
  ContentTypesNamespace =
    "http://schemas.openxmlformats.org/package/2006/content-types"
  DocumentRelationships =
    "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
  CorePropertiesRelationship =
    "http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties"
  ExtendedPropertiesRelationship =
    "http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties"
  MimeXml = "application/xml"
  MimeRelationships = "application/vnd.openxmlformats-package.relationships+xml"
  MimeSheetMain =
    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"
  MimeWorksheet =
    "application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"
  MimeStyles =
    "application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"
  MimeSharedStrings =
    "application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"
  MimeTheme =
    "application/vnd.openxmlformats-officedocument.theme+xml"
  MimeCoreProperties =
    "application/vnd.openxmlformats-package.core-properties+xml"
  MimeExtendedProperties =
    "application/vnd.openxmlformats-officedocument.extended-properties+xml"
  CoreNamespace =
    "http://schemas.openxmlformats.org/package/2006/metadata/core-properties"
  DublinCoreNamespace = "http://purl.org/dc/elements/1.1/"
  DublinTermsNamespace = "http://purl.org/dc/terms/"
  SchemaInstanceNamespace = "http://www.w3.org/2001/XMLSchema-instance"
  ExtendedPropertiesNamespace =
    "http://schemas.openxmlformats.org/officeDocument/2006/extended-properties"

type
  XlSheetElementKind* = enum
    ## Worksheet child elements in the order required by ECMA-376.
    ## The enum declaration itself is the single source of truth for the
    ## serializer: elements are emitted by ascending ordinal value.
    sekSheetPr
    sekDimension
    sekSheetViews
    sekSheetFormatPr
    sekCols
    sekSheetData
    sekSheetCalcPr
    sekSheetProtection
    sekProtectedRanges
    sekScenarios
    sekAutoFilter
    sekSortState
    sekDataConsolidate
    sekCustomSheetViews
    sekMergeCells
    sekPhoneticPr
    sekConditionalFormatting
    sekDataValidations
    sekHyperlinks
    sekPrintOptions
    sekPageMargins
    sekPageSetup
    sekHeaderFooter
    sekRowBreaks
    sekColBreaks
    sekCustomProperties
    sekCellWatches
    sekIgnoredErrors
    sekSmartTags
    sekDrawing
    sekLegacyDrawing
    sekLegacyDrawingHF
    sekDrawingHF
    sekPicture
    sekOleObjects
    sekControls
    sekWebPublishItems
    sekTableParts
    sekExtLst

  XlWriteStringMode* = enum
    ## How text cells are stored in the generated workbook.
    wsmInline
      ## Write `inlineStr` cells and no shared-strings part (constant memory).
    wsmSharedTemp
      ## Stage shared strings in a temporary file and stream the part on close.

  XlWriteOptions* = object
    ## Options for `openStreamingWriter`.
    stringMode*: XlWriteStringMode = wsmInline
      ## Storage strategy for text cells.
    chunkSize*: int = 64 * 1024
      ## Size of the buffer flushed into the ZIP entry after each group of rows.
    largeIntegersAsText*: bool = false
      ## Store integers whose magnitude exceeds 2^53 as strings, preserving
      ## digits that binary64 cannot represent.
    compression*: bool = true
      ## Deflate streamed parts in independent parallel blocks.
    compressionLevel*: int = DefaultDeflateLevel
      ## zippy compression level used for the streamed blocks.
    compressionBlockSize*: int = DefaultDeflateBlockSize
      ## Size of each independently compressed block.
    compressionThreads*: int = 0
      ## Worker count; non-positive values select up to eight processors.
    stylesDocument*: styleDocument.XlStylesDocument = nil
      ## Optional open style document to reuse. When set, `registerStyle`
      ## appends formats to this document and `close` writes its styles and
      ## theme parts; the caller must keep the document open until then.

  XlWriteCellKind* = enum
    ## Value type of a cell passed to the streaming writer.
    wckNumber
    wckText
    wckRichText
      ## Text cell with per-run fonts.
    wckBoolean
    wckError
    wckEmpty
      ## Cell with no value, used for absent `Option` fields.

  XlWriteCell* = object
    ## One typed cell value, with an optional `cellXfs` style id and formula.
    kind*: XlWriteCellKind = wckNumber
    text*: string = ""
      ## Value for text and error cells, or the cached result of a text formula.
    number*: float = 0
      ## Value for float cells.
    hasInteger*: bool = false
      ## Whether this numeric cell carries an exact integer value.
    integer*: int64 = 0
      ## Exact value for integer cells created by `numberCell`.
    integerText*: string = ""
      ## Exact decimal value for unsigned integers above `high(int64)`.
    boolean*: bool = false
      ## Value for boolean cells.
    riches*: XlRiches = @[]
      ## Runs of a `wckRichText` cell; empty for other cell kinds.
    style*: int = 0
      ## Id returned by `XlFormatRegistry.registerFormat`; 0 is the default.
    formula*: string = ""
      ## Formula source without a leading `=`; empty when the cell has none.

  XlStreamingWriter* = ref object
    ## Writer for a new workbook with one worksheet.
    zip: XlZipWriter
    sheet: XlZipStreamEntry
    deflatedSheet: XlZipDeflateEntry
    options: XlWriteOptions
    sheetName: string
    registry*: XlFormatRegistry
      ## Format registry; register styles before writing the cells that use them.
    buffer: string
    activeRow: int
    lastRow: int
    lastColumn: int
    stringCount: int
    stringFile: File
    stringPath: string
    sheetDataStarted: bool
    sheetElements: array[XlSheetElementKind, seq[string]]
    elementBytes: int
      ## Bounded size of the buffered worksheet elements around `sheetData`.
    closed: bool

const
  SheetElementNames: array[XlSheetElementKind, string] = [
    "sheetPr", "dimension", "sheetViews", "sheetFormatPr", "cols",
    "sheetData", "sheetCalcPr", "sheetProtection", "protectedRanges",
    "scenarios", "autoFilter", "sortState", "dataConsolidate",
    "customSheetViews", "mergeCells", "phoneticPr", "conditionalFormatting",
    "dataValidations", "hyperlinks", "printOptions", "pageMargins",
    "pageSetup", "headerFooter", "rowBreaks", "colBreaks",
    "customProperties", "cellWatches", "ignoredErrors", "smartTags",
    "drawing", "legacyDrawing", "legacyDrawingHF", "drawingHF", "picture",
    "oleObjects", "controls", "webPublishItems", "tableParts", "extLst"]
  MaxSheetElementBytes = 16 * 1024 * 1024
    ## Upper bound of the elements buffered around `sheetData`.

proc defaultWriteOptions*(): XlWriteOptions {.inline.} =
  ## Inline strings, a 64 KiB chunk buffer and numeric large integers.
  XlWriteOptions()

proc failWrite(message: string) {.noreturn.} =
  raise newException(XlWriteError, message)

proc numberCell*(value: SomeNumber, style = 0, formula = ""): XlWriteCell =
  ## Construct a numeric cell; integers and floats are both accepted.
  ##
  ## Integer inputs keep their exact decimal value instead of being converted
  ## to binary64. Unsigned values above `high(int64)` are kept as decimal text.
  when value is SomeInteger:
    when value is SomeUnsignedInt:
      let unsigned = uint64(value)
      if unsigned > uint64(high(int64)):
        return XlWriteCell(kind: wckNumber, hasInteger: true,
                           integerText: $value, style: style, formula: formula)
    result = XlWriteCell(kind: wckNumber, hasInteger: true,
                         integer: int64(value), style: style, formula: formula)
  else:
    result = XlWriteCell(kind: wckNumber, number: value.float, style: style,
                         formula: formula)

proc textCell*(value: string, style = 0, formula = ""): XlWriteCell =
  ## Construct a text cell, stored according to the writer's string mode.
  result = XlWriteCell(kind: wckText, text: value, style: style,
                       formula: formula)

proc richTextCell*(runs: XlRiches, style = 0, formula = ""): XlWriteCell =
  ## Construct a string cell with one `<r>` per run, including its `<rPr>` fonts.
  ##
  ## `text` holds the concatenated run text and is used as the cached value of
  ## a formula cell. The writer stores the runs as `<is>` or `<si>` according
  ## to `XlWriteOptions.stringMode`.
  result = XlWriteCell(kind: wckRichText, text: richTextValue(runs),
                       riches: runs, style: style, formula: formula)

proc boolCell*(value: bool, style = 0): XlWriteCell =
  ## Construct a boolean cell.
  result = XlWriteCell(kind: wckBoolean, boolean: value, style: style)

proc errorCell*(value: string, style = 0): XlWriteCell =
  ## Construct an error cell, for example `#DIV/0!`.
  result = XlWriteCell(kind: wckError, text: value, style: style)

proc emptyCell*(style = 0): XlWriteCell =
  ## Construct a cell with no value. It is written as `<c r="..."/>`, optionally
  ## carrying a style, and is the representation used for absent `Option` fields.
  result = XlWriteCell(kind: wckEmpty, style: style)

proc columnName(column: int): string =
  ## Convert a one-based column index to its A1 letters.
  var value = column
  while value > 0:
    dec value
    result = chr(ord('A') + value mod 26) & result
    value = value div 26

proc addEscapedText(result: var string, value: string) =
  for c in value:
    case c
    of '&': result.add("&amp;")
    of '<': result.add("&lt;")
    of '>': result.add("&gt;")
    of '\n': result.add("&#10;")
    of '\r': result.add("&#13;")
    of '\t': result.add("&#9;")
    else:
      if byte(c) < 0x20:
        failWrite("control character " & $byte(c) & " cannot be written to XML")
      result.add(c)

proc addEscapedAttr(result: var string, value: string) =
  for c in value:
    case c
    of '&': result.add("&amp;")
    of '<': result.add("&lt;")
    of '>': result.add("&gt;")
    of '"': result.add("&quot;")
    else: result.add(c)

proc needsPreserve(value: string): bool =
  if value.len == 0:
    return false
  if value[0] in {' ', '\t', '\n', '\r'} or
     value[^1] in {' ', '\t', '\n', '\r'}:
    return true
  for c in value:
    if c in {'\n', '\r', '\t'}:
      return true
  false

proc uniqueTempPath(prefix: string): string =
  let stamp = $int(epochTime() * 1_000_000_000.0)
  for attempt in 0 .. 100:
    let candidate = getTempDir() / (prefix & "-" & $getCurrentProcessId() &
                                    "-" & stamp & "-" & $attempt & ".tmp")
    if not fileExists(candidate):
      return candidate
  failWrite("cannot allocate a temporary file for shared strings")

proc elementLocalName(xml: string): string =
  ## Return the local name of the first element in a trusted XML fragment.
  ## Declarations, closing tags and comments are rejected; a namespace prefix
  ## is stripped so callers may use either `x:mergeCells` or `mergeCells`.
  if xml.len < 3 or xml[0] != '<' or xml[1] in {'!', '?', '/'}:
    return ""
  var pos = 1
  while pos < xml.len and xml[pos] notIn {' ', '\t', '\r', '\n', '/', '>'}:
    inc pos
  let raw = xml[1 ..< pos]
  let colon = raw.find(':')
  if colon >= 0:
    result = raw[colon + 1 .. ^1]
  else:
    result = raw

proc writeSheetElement*(writer: XlStreamingWriter, kind: XlSheetElementKind,
                        xml: string) =
  ## Add a worksheet child element in the correct ECMA-376 position.
  ##
  ## Elements before `sheetData` must be supplied before the first row; they
  ## are kept in the output buffer until `<sheetData>` is opened. Elements
  ## after `sheetData` are buffered and emitted in schema order on `close`.
  ## `xml` must be one complete element whose local name matches `kind`; it is
  ## inserted verbatim, so callers are responsible for escaping attribute and
  ## text values. `sheetData` itself is managed by the writer.
  if writer.closed:
    failWrite("writer is closed")
  if kind == sekSheetData:
    failWrite("sheetData is managed by the writer")
  let expected = SheetElementNames[kind]
  if elementLocalName(xml) != expected:
    failWrite("expected a <" & expected & "> fragment, got: " & xml[0 ..< min(xml.len, 64)])
  if xml.find("</worksheet") >= 0 or xml.find("<worksheet") >= 0 or
     xml.find("<!") >= 0 or xml.find("<?") >= 0:
    failWrite("worksheet fragments cannot contain declarations or the root element")

  if ord(kind) < ord(sekSheetData) and writer.sheetDataStarted:
    failWrite("<" & expected & "> must be written before the first row")
  if kind != sekConditionalFormatting and writer.sheetElements[kind].len > 0:
    failWrite("worksheet element <" & expected & "> can only be written once")
  if writer.elementBytes + xml.len > MaxSheetElementBytes:
    failWrite("buffered worksheet elements exceed the configured limit")
  writer.sheetElements[kind].add(xml)
  inc writer.elementBytes, xml.len

proc appendPreSheetElements(writer: XlStreamingWriter) =
  ## Append the buffered elements that precede `sheetData`, in schema order.
  for kind in low(XlSheetElementKind) ..< sekSheetData:
    for fragment in writer.sheetElements[kind]:
      writer.buffer.add(fragment)

proc setDimension*(writer: XlStreamingWriter, reference: string) =
  ## Set the worksheet `<dimension>` to an A1 range such as `A1:J100`.
  var fragment = newStringOfCap(reference.len + 32)
  fragment.add("<dimension ref=\"")
  addEscapedAttr(fragment, reference)
  fragment.add("\"/>")
  writer.writeSheetElement(sekDimension, fragment)

proc setColumnWidths*(writer: XlStreamingWriter, widths: openArray[float]) =
  ## Set worksheet column widths, in Excel character units.
  ##
  ## Consecutive columns with the same width are grouped into one `<col>`
  ## element. This must be called before the first row; widths outside
  ## `0 .. 255` are rejected.
  if writer.closed:
    failWrite("writer is closed")
  if writer.sheetDataStarted:
    failWrite("<cols> must be written before the first row")
  if widths.len == 0:
    return
  var fragment = newStringOfCap(widths.len * 64 + 16)
  fragment.add("<cols>")
  var index = 0
  while index < widths.len:
    let width = widths[index]
    if not (width > 0.0) or width > 255.0:
      failWrite("column width must be within 0 and 255: " & $width)
    var last = index
    while last + 1 < widths.len and widths[last + 1] == width:
      inc last
    fragment.add("<col min=\"")
    fragment.add($(index + 1))
    fragment.add("\" max=\"")
    fragment.add($(last + 1))
    fragment.add("\" width=\"")
    appendNumber(fragment, width)
    fragment.add("\" customWidth=\"1\"/>")
    index = last + 1
  fragment.add("</cols>")
  writer.writeSheetElement(sekCols, fragment)

proc writeSheetChunk(writer: XlStreamingWriter, chunk: string) =
  if writer.options.compression:
    writer.deflatedSheet.writeChunk(chunk)
  else:
    writer.sheet.writeChunk(chunk)

proc finishSheetEntry(writer: XlStreamingWriter) =
  if writer.options.compression:
    writer.deflatedSheet.finishEntry()
  else:
    writer.sheet.finishEntry()

proc flushBuffer(writer: XlStreamingWriter) =
  if writer.buffer.len > 0:
    writer.writeSheetChunk(writer.buffer)
    writer.buffer.setLen(0)

proc appendBuffer(writer: XlStreamingWriter, chunk: string) =
  writer.buffer.add(chunk)
  if writer.buffer.len >= writer.options.chunkSize:
    writer.flushBuffer()

proc openStreamingWriter*(path: string, sheetName = "Sheet1",
                          options = defaultWriteOptions()): XlStreamingWriter =
  ## Create a new workbook at `path` and start its only worksheet.
  ##
  ## Rows must be written with increasing numbers. Call `close` to finish the
  ## worksheet, styles, package parts and ZIP archive.
  if options.chunkSize <= 0:
    failWrite("chunkSize must be positive")
  validateSheetName(sheetName)
  result = XlStreamingWriter(
    zip: openZipWriter(path),
    options: options,
    sheetName: sheetName,
    registry: newFormatRegistry(),
    buffer: newStringOfCap(max(options.chunkSize, 4096)))
  if options.compression:
    result.deflatedSheet = result.zip.beginDeflatedEntry(
      "xl/worksheets/sheet1.xml", options.compressionLevel,
      options.compressionBlockSize, options.compressionThreads)
  else:
    result.sheet = result.zip.beginEntry("xl/worksheets/sheet1.xml")
  result.buffer.add(XmlHeader & "<worksheet xmlns=\"" & MainNamespace & "\">")
  if options.stringMode == wsmSharedTemp:
    result.stringPath = uniqueTempPath("xl-shared")
    try:
      result.stringFile = syncio.open(result.stringPath, fmWrite)
    except IOError as ex:
      failWrite("cannot create shared strings file: " & ex.msg)

proc registerStyle*(writer: XlStreamingWriter, style: XlStyle): int =
  ## Register `style` and return the `cellXfs` id to put in `XlWriteCell.style`.
  ##
  ## With `XlWriteOptions.stylesDocument` this reuses an equal existing record
  ## and appends to that document; otherwise it uses the local format registry.
  if writer.options.stylesDocument != nil:
    writer.options.stylesDocument.registerStyle(style)
  else:
    writer.registry.registerFormat(style)

proc beginRow*(writer: XlStreamingWriter, row: int, height = 0.0) =
  ## Start row `row`, which must be greater than every previous row.
  ##
  ## A positive `height` is written in points with `customHeight="1"`; zero
  ## leaves the row at the worksheet default.
  if writer.closed:
    failWrite("writer is closed")
  if writer.activeRow != 0:
    failWrite("row " & $writer.activeRow & " was not ended")
  validateExcelRow(row)
  if row <= writer.lastRow:
    failWrite("rows must be written in ascending order")
  if not writer.sheetDataStarted:
    writer.appendPreSheetElements()
    writer.buffer.add("<sheetData>")
    writer.sheetDataStarted = true
    writer.flushBuffer()
  var attributes = ""
  if height > 0.0:
    if not (height <= 409.5):
      failWrite("row height must be within 0 and 409.5 points: " & $height)
    attributes = " ht=\"" & formatNumber(height) & "\" customHeight=\"1\""
  writer.appendBuffer("<row r=\"" & $row & "\"" & attributes & ">")
  writer.activeRow = row
  writer.lastColumn = 0

proc endRow*(writer: XlStreamingWriter) =
  ## Finish the row started by `beginRow`.
  if writer.closed or writer.activeRow == 0:
    failWrite("no row is open")
  writer.appendBuffer("</row>")
  writer.lastRow = writer.activeRow
  writer.activeRow = 0
  writer.lastColumn = 0

proc appendSharedString(writer: XlStreamingWriter, value: string): int =
  var fragment = newStringOfCap(value.len + 64)
  fragment.add("<si><t")
  if needsPreserve(value):
    fragment.add(" xml:space=\"preserve\"")
  fragment.add('>')
  addEscapedText(fragment, value)
  fragment.add("</t></si>")
  try:
    writer.stringFile.write(fragment)
  except IOError as ex:
    failWrite("cannot write shared strings file: " & ex.msg)
  result = writer.stringCount
  inc writer.stringCount

proc appendSharedString(writer: XlStreamingWriter, runs: XlRiches): int =
  var fragment = serializeRichText(runs, "si")
  try:
    writer.stringFile.write(fragment)
  except IOError as ex:
    failWrite("cannot write shared strings file: " & ex.msg)
  result = writer.stringCount
  inc writer.stringCount

proc isLargeInteger(cell: XlWriteCell): bool {.inline.} =
  if not cell.hasInteger:
    return false
  if cell.integerText.len > 0:
    exceedsExactInteger(cell.integerText)
  else:
    exceedsExactInteger(cell.integer)

proc integerDigits(cell: XlWriteCell): string {.inline.} =
  if cell.integerText.len > 0:
    cell.integerText
  else:
    formatInteger(cell.integer)

proc cellLocation(writer: XlStreamingWriter, column: int): string =
  "cell " & columnName(column) & $writer.activeRow

proc writeCell*(writer: XlStreamingWriter, column: int, cell: XlWriteCell) =
  ## Write `cell` at `column` in the currently open row.
  ##
  ## Columns are one-based and must be written in ascending order, so gaps are
  ## simply skipped. An empty row is allowed.
  if writer.closed or writer.activeRow == 0:
    failWrite("no row is open")
  validateExcelColumn(column)
  if column <= writer.lastColumn:
    failWrite("columns must be written in ascending order")
  if cell.style < 0:
    failWrite("style id cannot be negative")
  if cell.kind == wckEmpty and cell.formula.len > 0:
    failWrite("empty cells cannot have formulas")
  if cell.kind in {wckText, wckRichText, wckError}:
    validateCellText(cell.text, cellLocation(writer, column))
  if cell.kind == wckRichText:
    for run in cell.riches:
      validateCellText(run.text, cellLocation(writer, column))
  let storeAsText = isLargeInteger(cell) and writer.options.largeIntegersAsText
  var digits = ""
  if storeAsText:
    digits = cell.integerDigits()
    validateCellText(digits, cellLocation(writer, column))

  let hasFormula = cell.formula.len > 0
  var xml = newStringOfCap(max(cell.text.len, digits.len) + 128)
  xml.add("<c r=\"")
  xml.add(columnName(column))
  xml.add($writer.activeRow)
  xml.add('"')
  if cell.style != 0:
    xml.add(" s=\"")
    xml.add($cell.style)
    xml.add('"')
  case cell.kind
  of wckNumber:
    if storeAsText:
      if hasFormula:
        xml.add(" t=\"str\"")
      elif writer.options.stringMode == wsmInline:
        xml.add(" t=\"inlineStr\"")
      else:
        xml.add(" t=\"s\"")
  of wckBoolean:
    xml.add(" t=\"b\"")
  of wckError:
    xml.add(" t=\"e\"")
  of wckText, wckRichText:
    if hasFormula:
      xml.add(" t=\"str\"")
    elif writer.options.stringMode == wsmInline:
      xml.add(" t=\"inlineStr\"")
    else:
      xml.add(" t=\"s\"")
  of wckEmpty:
    discard
  if cell.kind == wckEmpty:
    xml.add("/>")
    writer.appendBuffer(xml)
    writer.lastColumn = column
    return
  xml.add('>')
  if hasFormula:
    xml.add("<f>")
    addEscapedText(xml, cell.formula)
    xml.add("</f>")
  case cell.kind
  of wckNumber:
    if storeAsText:
      if hasFormula:
        xml.add("<v>")
        addEscapedText(xml, digits)
        xml.add("</v>")
      elif writer.options.stringMode == wsmInline:
        xml.add("<is><t>")
        addEscapedText(xml, digits)
        xml.add("</t></is>")
      else:
        xml.add("<v>")
        xml.add($writer.appendSharedString(digits))
        xml.add("</v>")
    elif cell.hasInteger:
      xml.add("<v>")
      if cell.integerText.len > 0:
        xml.add(cell.integerText)
      else:
        appendInteger(xml, cell.integer)
      xml.add("</v>")
    else:
      xml.add("<v>")
      appendNumber(xml, cell.number)
      xml.add("</v>")
  of wckBoolean:
    xml.add("<v>")
    xml.add(if cell.boolean: '1' else: '0')
    xml.add("</v>")
  of wckError:
    xml.add("<v>")
    addEscapedText(xml, cell.text)
    xml.add("</v>")
  of wckText:
    if hasFormula:
      xml.add("<v>")
      addEscapedText(xml, cell.text)
      xml.add("</v>")
    elif writer.options.stringMode == wsmInline:
      xml.add("<is><t")
      if needsPreserve(cell.text):
        xml.add(" xml:space=\"preserve\"")
      xml.add('>')
      addEscapedText(xml, cell.text)
      xml.add("</t></is>")
    else:
      xml.add("<v>")
      xml.add($writer.appendSharedString(cell.text))
      xml.add("</v>")
  of wckRichText:
    if hasFormula:
      xml.add("<v>")
      addEscapedText(xml, cell.text)
      xml.add("</v>")
    elif writer.options.stringMode == wsmInline:
      xml.add serializeRichText(cell.riches, "is")
    else:
      xml.add("<v>")
      xml.add($writer.appendSharedString(cell.riches))
      xml.add("</v>")
  of wckEmpty:
    discard
  xml.add("</c>")
  writer.appendBuffer(xml)
  writer.lastColumn = column

proc writeRow*(writer: XlStreamingWriter, row: int,
               cells: openArray[XlWriteCell], height = 0.0) =
  ## Write a complete row with cells starting at column A.
  ## An optional positive `height` is emitted in points.
  writer.beginRow(row, height)
  for i, cell in cells:
    writer.writeCell(i + 1, cell)
  writer.endRow()

proc writeSharedStringsPart(writer: XlStreamingWriter) =
  if writer.options.compression:
    var entry = writer.zip.beginDeflatedEntry(
      "xl/sharedStrings.xml", writer.options.compressionLevel,
      writer.options.compressionBlockSize, writer.options.compressionThreads)
    try:
      entry.writeChunk(XmlHeader & "<sst xmlns=\"" & MainNamespace &
        "\" count=\"" & $writer.stringCount & "\" uniqueCount=\"" &
        $writer.stringCount & "\">")
      var file = syncio.open(writer.stringPath, fmRead)
      var buffer = newString(max(writer.options.chunkSize, 4096))
      while not endOfFile(file):
        let read = file.readBuffer(cast[pointer](buffer[0].addr), buffer.len)
        if read <= 0:
          break
        entry.writeChunk(buffer[0 ..< read])
      file.close()
      entry.writeChunk("</sst>")
      entry.finishEntry()
    except CatchableError:
      entry.abort()
      raise
  else:
    var entry = writer.zip.beginEntry("xl/sharedStrings.xml")
    entry.writeChunk(XmlHeader & "<sst xmlns=\"" & MainNamespace & "\" count=\"" &
                     $writer.stringCount & "\" uniqueCount=\"" &
                     $writer.stringCount & "\">")
    var file = syncio.open(writer.stringPath, fmRead)
    var buffer = newString(max(writer.options.chunkSize, 4096))
    while not endOfFile(file):
      let read = file.readBuffer(cast[pointer](buffer[0].addr), buffer.len)
      if read <= 0:
        break
      entry.writeChunk(buffer[0 ..< read])
    file.close()
    entry.writeChunk("</sst>")
    entry.finishEntry()
  removeFile(writer.stringPath)
  writer.stringPath = ""

proc contentTypesXml(sharedStrings, theme: bool): string =
  result = newStringOfCap(1024)
  result.add(XmlHeader)
  result.add("<Types xmlns=\"")
  result.add(ContentTypesNamespace)
  result.add("\">")
  result.add("<Default Extension=\"rels\" ContentType=\"")
  result.add(MimeRelationships)
  result.add("\"/>")
  result.add("<Default Extension=\"xml\" ContentType=\"")
  result.add(MimeXml)
  result.add("\"/>")
  result.add("<Override PartName=\"/xl/workbook.xml\" ContentType=\"")
  result.add(MimeSheetMain)
  result.add("\"/>")
  result.add("<Override PartName=\"/xl/worksheets/sheet1.xml\" ContentType=\"")
  result.add(MimeWorksheet)
  result.add("\"/>")
  result.add("<Override PartName=\"/xl/styles.xml\" ContentType=\"")
  result.add(MimeStyles)
  result.add("\"/>")
  if sharedStrings:
    result.add("<Override PartName=\"/xl/sharedStrings.xml\" ContentType=\"")
    result.add(MimeSharedStrings)
    result.add("\"/>")
  if theme:
    result.add("<Override PartName=\"/xl/theme/theme1.xml\" ContentType=\"")
    result.add(MimeTheme)
    result.add("\"/>")
  result.add("<Override PartName=\"/docProps/core.xml\" ContentType=\"")
  result.add(MimeCoreProperties)
  result.add("\"/>")
  result.add("<Override PartName=\"/docProps/app.xml\" ContentType=\"")
  result.add(MimeExtendedProperties)
  result.add("\"/></Types>")

proc packageRelsXml(): string =
  XmlHeader & "<Relationships xmlns=\"" & RelationshipsNamespace & "\">" &
    "<Relationship Id=\"rId1\" Type=\"" & DocumentRelationships &
    "/officeDocument\" Target=\"xl/workbook.xml\"/>" &
    "<Relationship Id=\"rId2\" Type=\"" & CorePropertiesRelationship &
    "\" Target=\"docProps/core.xml\"/>" &
    "<Relationship Id=\"rId3\" Type=\"" & ExtendedPropertiesRelationship &
    "\" Target=\"docProps/app.xml\"/></Relationships>"

proc workbookXml(sheetName: string): string =
  result = newStringOfCap(512)
  result.add(XmlHeader)
  result.add("<workbook xmlns=\"")
  result.add(MainNamespace)
  result.add("\" xmlns:r=\"")
  result.add(DocumentRelationships)
  result.add("\"><sheets><sheet name=\"")
  addEscapedAttr(result, sheetName)
  result.add("\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>")

proc workbookRelsXml(sharedStrings, theme: bool): string =
  result = newStringOfCap(768)
  result.add(XmlHeader)
  result.add("<Relationships xmlns=\"")
  result.add(RelationshipsNamespace)
  result.add("\">")
  result.add("<Relationship Id=\"rId1\" Type=\"")
  result.add(DocumentRelationships)
  result.add("/worksheet\" Target=\"worksheets/sheet1.xml\"/>")
  result.add("<Relationship Id=\"rId2\" Type=\"")
  result.add(DocumentRelationships)
  result.add("/styles\" Target=\"styles.xml\"/>")
  if sharedStrings:
    result.add("<Relationship Id=\"rId3\" Type=\"")
    result.add(DocumentRelationships)
    result.add("/sharedStrings\" Target=\"sharedStrings.xml\"/>")
  if theme:
    result.add("<Relationship Id=\"rId4\" Type=\"")
    result.add(DocumentRelationships)
    result.add("/theme\" Target=\"theme/theme1.xml\"/>")
  result.add("</Relationships>")

proc corePropertiesXml(): string =
  XmlHeader & "<cp:coreProperties xmlns:cp=\"" & CoreNamespace &
    "\" xmlns:dc=\"" & DublinCoreNamespace & "\" xmlns:dcterms=\"" &
    DublinTermsNamespace & "\" xmlns:xsi=\"" & SchemaInstanceNamespace &
    "\"><dc:creator>xl</dc:creator><cp:lastModifiedBy>xl</cp:lastModifiedBy>" &
    "</cp:coreProperties>"

proc appPropertiesXml(): string =
  XmlHeader & "<Properties xmlns=\"" & ExtendedPropertiesNamespace &
    "\"><Application>xl</Application></Properties>"

proc writePackageParts(writer: XlStreamingWriter, theme: bool) =
  let shared = writer.options.stringMode == wsmSharedTemp
  writer.zip.addEntry("[Content_Types].xml", contentTypesXml(shared, theme))
  writer.zip.addEntry("_rels/.rels", packageRelsXml())
  writer.zip.addEntry("xl/workbook.xml", workbookXml(writer.sheetName))
  writer.zip.addEntry("xl/_rels/workbook.xml.rels", workbookRelsXml(shared, theme))
  writer.zip.addEntry("docProps/core.xml", corePropertiesXml())
  writer.zip.addEntry("docProps/app.xml", appPropertiesXml())

proc close*(writer: XlStreamingWriter) =
  ## Finish all parts and close the generated workbook.
  ##
  ## An optional `stylesDocument` is serialized but not closed; its owner must
  ## keep it open until this call returns.
  if writer.closed:
    return
  try:
    if writer.activeRow != 0:
      writer.endRow()
    if writer.sheetDataStarted:
      writer.flushBuffer()
      writer.writeSheetChunk("</sheetData>")
    else:
      writer.appendPreSheetElements()
      writer.flushBuffer()
      writer.writeSheetChunk("<sheetData></sheetData>")
      writer.sheetDataStarted = true
    for kind in succ(sekSheetData) .. high(XlSheetElementKind):
      for fragment in writer.sheetElements[kind]:
        writer.writeSheetChunk(fragment)
    writer.writeSheetChunk("</worksheet>")
    writer.finishSheetEntry()
    let document = writer.options.stylesDocument
    let themeData = if document != nil: document.themeXml() else: ""
    if document != nil:
      writer.zip.addEntry(StylesPart, document.serializeStyles())
      if themeData.len > 0:
        writer.zip.addEntry("xl/theme/theme1.xml", themeData)
    else:
      writer.registry.flush(writer.zip)
    if writer.options.stringMode == wsmSharedTemp:
      if writer.stringPath.len > 0:
        writer.stringFile.close()
        writer.writeSharedStringsPart()
    writePackageParts(writer, themeData.len > 0)
    writer.zip.close()
    writer.closed = true
  except CatchableError:
    if writer.options.compression:
      writer.deflatedSheet.abort()
    writer.zip.abort()
    if writer.stringPath.len > 0:
      try:
        writer.stringFile.close()
      except IOError:
        discard
      try:
        removeFile(writer.stringPath)
      except IOError:
        discard
      writer.stringPath = ""
    writer.closed = true
    raise
