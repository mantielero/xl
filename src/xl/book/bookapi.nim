#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Ergonomic v2 API for creating, reading and editing workbooks.
##
## Indices are 1-based at this boundary (`ws[3, 2]` is `B3`) and A1 references
## are accepted everywhere. The types wrap the editor engine (`book/workbook`):
##
## - `Workbook` — `newWorkbook`, `openWorkbook`, `addSheet`, `[]`, `save`, `close`;
## - `Sheet`    — cell read/write by A1 or `(row, col)`, `append`, `range`;
## - `Cell`     — a handle to one cell (`value`, typed accessors);
## - `Range`    — a rectangle of cells.
##
## Reading returns `Value`; writing accepts `Value` or any primitive that
## converts to it (`string`, numbers, `bool`, `DateTime`).

import std/[os, strutils, times]
import ../core/value
import ../core/refs
import ../core/errors
import ./model
import ./convert
import ./sheetxml
import ./workbook
import ./create

export value, refs

type
  Workbook* = ref object
    ## A workbook that can be created or opened for editing.
    doc: XlWorkbookDocument
    owned: bool
      ## True when this handle opened/created the document (so `save` may write).

  Sheet* = ref object
    ## One worksheet of a `Workbook`.
    book: Workbook
    index: int

  Cell* = object
    ## A handle to one cell (`sheet` + 1-based row/column).
    sheet*: Sheet
    row*: int
      ## 1-based row.
    col*: int
      ## 1-based column.

  Range* = object
    ## A rectangle of cells (1-based, inclusive).
    sheet*: Sheet
    firstRow*, firstCol*: int
    lastRow*, lastCol*: int

# ----------------------------------------------------------------------------
# Reference parsing
# ----------------------------------------------------------------------------

proc parseA1(value: string): tuple[row, col: int] =
  ## `C5` -> (5, 3) with 1-based coordinates.
  var i = 0
  var col = 0
  while i < value.len and value[i] in {'A'..'Z', 'a'..'z', '$'}:
    if value[i] != '$':
      col = col * 26 + (ord(value[i].toUpperAscii) - ord('A') + 1)
    inc i
  var row = 0
  while i < value.len and (value[i] in {'0'..'9', '$'}):
    if value[i] != '$':
      row = row * 10 + (ord(value[i]) - ord('0'))
    inc i
  (row, col)

proc a1Ref(row, col: int): string =
  ## (1-based row, 1-based col) -> A1, e.g. (3, 2) -> "B3".
  cellRef((row - 1, col - 1))

# ----------------------------------------------------------------------------
# Workbook
# ----------------------------------------------------------------------------

proc newWorkbook*(name = "Sheet1"): Workbook =
  ## Create a new workbook with one worksheet called `name`.
  ##
  ## The workbook lives in a temporary file until it is saved; `save("out.xlsx")`
  ## writes it to the requested path. Additional sheets are added by a later
  ## increment (package part creation is not wired yet).
  let seed = getTempDir() / "xl-new-" & $getCurrentProcessId() & "-" &
    $epochTime().int & ".xlsx"
  writeMinimalPackage(seed, name)
  Workbook(doc: openWorkbookDocument(seed), owned: true)

proc addSheet*(wb: Workbook, name: string): Sheet =
  ## Add a worksheet.
  ##
  ## Only a workbook opened from a file with the working part set can gain
  ## sheets today; creating extra parts in a package is a later increment.
  raise newException(XlError,
    "adding sheets to an existing package is not supported yet; " &
    "open a file that already has the sheet")

proc openWorkbook*(path: string, password = ""): Workbook =
  ## Open an existing workbook for editing (lazy sheet loading).
  Workbook(doc: openWorkbookDocument(path, password), owned: true)

proc sheetCount*(wb: Workbook): int =
  ## Number of worksheets, or 0 for a not-yet-opened workbook.
  if wb.doc == nil: 0 else: wb.doc.sheets.len

proc `[]`*(wb: Workbook, index: int): Sheet =
  ## Worksheet by 1-based index.
  Sheet(book: wb, index: index - 1)

proc `[]`*(wb: Workbook, name: string): Sheet =
  ## Worksheet by name.
  for i, s in wb.doc.sheets:
    if s.name == name:
      return Sheet(book: wb, index: i)
  raise newException(XlError, "sheet not found: " & name)

proc active*(wb: Workbook): Sheet =
  ## The first worksheet.
  Sheet(book: wb, index: 0)

proc save*(wb: Workbook, path = "") =
  ## Save the workbook. With `path` empty it is saved back to its own path.
  saveWorkbookDocument(wb.doc, path)

proc close*(wb: Workbook) =
  ## Release the workbook's open files.
  if wb.doc != nil:
    close(wb.doc)
    wb.doc = nil

# ----------------------------------------------------------------------------
# Sheet internals
# ----------------------------------------------------------------------------

proc ensureSheet(sheet: Sheet): XlBookSheet =
  let doc = sheet.book.doc
  if doc == nil:
    raise newException(XlError, "workbook is not open")
  if sheet.index < 0 or sheet.index >= doc.sheets.len:
    raise newException(XlError, "sheet index out of range")
  result = doc.sheets[sheet.index]
  result.ensureLoaded(doc.pkg)

proc modelOf(sheet: Sheet): XlSheetModel {.inline.} =
  sheet.ensureSheet().document.model

proc name*(sheet: Sheet): string =
  ## Worksheet name.
  sheet.book.doc.sheets[sheet.index].name

proc sharedStrings(sheet: Sheet): seq[string] =
  ## Shared strings of the workbook, if present.
  let doc = sheet.book.doc
  if doc == nil or not doc.pkg.hasPart("xl/sharedStrings.xml"):
    return @[]
  let xml = doc.pkg.readPart("xl/sharedStrings.xml")
  var i = 0
  while true:
    let open = xml.find("<t", i)
    if open < 0:
      break
    let gt = xml.find('>', open)
    if gt < 0:
      break
    if xml[gt - 1] == '/':
      result.add ""
      i = gt + 1
      continue
    let close = xml.find("</t>", gt)
    if close < 0:
      break
    result.add xml[gt + 1 ..< close]
    i = close + 4

# ----------------------------------------------------------------------------
# Cell read / write
# ----------------------------------------------------------------------------

proc cellModel(sheet: Sheet, row, col: int): XlCellValue {.inline.} =
  sheet.modelOf().cell(row - 1, col - 1)

proc value*(cell: Cell): Value =
  ## The cell's value.
  toPublicValue(cell.sheet.cellModel(cell.row, cell.col),
                cell.sheet.sharedStrings)

proc `[]`*(sheet: Sheet, a1: string): Cell =
  ## Cell by A1 reference.
  let (row, col) = parseA1(a1)
  Cell(sheet: sheet, row: row, col: col)

proc `[]`*(sheet: Sheet, rc: (int, int)): Cell =
  ## Cell by 1-based `(row, col)`.
  Cell(sheet: sheet, row: rc[0], col: rc[1])

proc `[]`*(sheet: Sheet, row, col: int): Cell =
  ## Cell by 1-based row and column (`ws[3, 2]` is `B3`).
  Cell(sheet: sheet, row: row, col: col)

proc `[]=`*(cell: Cell, value: Value) =
  ## Write a value into the cell.
  let sheet = cell.sheet
  var modelValue = toModelValue(value)
  if value.kind == xvkDate:
    # Date cells need a date number format; use the built-in id 14 (m/d/yy) via
    # the style table in a later phase. For now store as a date kind so the
    # serializer and reader treat it as a date.
    discard
  sheet.modelOf().setCell(cell.row - 1, cell.col - 1, modelValue)
  sheet.ensureSheet().dirty = true

proc `[]=`*(sheet: Sheet, a1: string, value: Value) =
  ## Write a value by A1 reference.
  sheet[a1][] = value

proc `[]=`*(sheet: Sheet, rc: (int, int), value: Value) =
  ## Write a value by 1-based `(row, col)`.
  sheet[rc][] = value

proc `[]=`*(sheet: Sheet, row, col: int, value: Value) =
  ## Write a value by 1-based row and column.
  sheet[(row, col)][] = value

# ----------------------------------------------------------------------------
# Range
# ----------------------------------------------------------------------------

proc range*(sheet: Sheet, a1: string): Range =
  ## A rectangle from an A1 range (`A1:C3`) or a single cell (`B2`).
  let colon = a1.find(':')
  if colon < 0:
    let (row, col) = parseA1(a1)
    Range(sheet: sheet, firstRow: row, firstCol: col, lastRow: row, lastCol: col)
  else:
    let (r1, c1) = parseA1(a1[0 ..< colon])
    let (r2, c2) = parseA1(a1[colon + 1 .. ^1])
    Range(sheet: sheet,
          firstRow: min(r1, r2), firstCol: min(c1, c2),
          lastRow: max(r1, r2), lastCol: max(c1, c2))

iterator cells*(r: Range): Cell =
  ## Iterate the cells of a range in row-major order.
  for row in r.firstRow .. r.lastRow:
    for col in r.firstCol .. r.lastCol:
      yield Cell(sheet: r.sheet, row: row, col: col)

iterator items*(r: Range): Cell =
  ## Iterate the cells of a range in row-major order (`for c in range`).
  for row in r.firstRow .. r.lastRow:
    for col in r.firstCol .. r.lastCol:
      yield Cell(sheet: r.sheet, row: row, col: col)

proc `[]=`*(r: Range, value: Value) =
  ## Write the same value into every cell of the range.
  for row in r.firstRow .. r.lastRow:
    for col in r.firstCol .. r.lastCol:
      Cell(sheet: r.sheet, row: row, col: col)[] = value

proc refText*(cell: Cell): string =
  ## A1 reference of a cell.
  a1Ref(cell.row, cell.col)

proc refText*(r: Range): string =
  ## A1 reference of a range.
  a1Ref(r.firstRow, r.firstCol) & ":" & a1Ref(r.lastRow, r.lastCol)

# ----------------------------------------------------------------------------
# append / merge / freeze / column width
# ----------------------------------------------------------------------------

proc append*(sheet: Sheet, values: varargs[Value]) =
  ## Append a row after the last used row.
  ##
  ## With no prior cells the first `append` writes row 1.
  let model = sheet.modelOf()
  var nextRow = 0
  for row in model.rows:
    nextRow = row + 1
  for i, value in values:
    Cell(sheet: sheet, row: nextRow + 1, col: i + 1)[] = value

proc merge*(r: Range) =
  ## Merge the cells of a range into one.
  let bs = r.sheet.ensureSheet()
  let a1 = a1Ref(r.firstRow, r.firstCol) & ":" & a1Ref(r.lastRow, r.lastCol)
  if a1 notin bs.document.merges:
    bs.document.merges.add a1
  bs.dirty = true

proc freeze*(sheet: Sheet, rows = 0, cols = 0) =
  ## Freeze `rows` top rows and `cols` left columns.
  let bs = sheet.ensureSheet()
  bs.document.freezeRows = rows
  bs.document.freezeCols = cols
  bs.dirty = true

type
  Column* = object
    ## A column handle for setting width.
    sheet*: Sheet
    index*: int
      ## Zero-based column index.

proc col*(sheet: Sheet, name: string): Column =
  ## Column by A1 letters (`"A"`, `"C"`).
  var idx = 0
  for c in name:
    let upper = c.toUpperAscii
    if upper < 'A' or upper > 'Z':
      raise newException(XlError, "invalid column name: " & name)
    idx = idx * 26 + (ord(upper) - ord('A') + 1)
  Column(sheet: sheet, index: idx - 1)

proc `width=`*(c: Column, width: float) =
  ## Set the width of a column (character units).
  let bs = c.sheet.ensureSheet()
  for item in bs.document.columnWidths.mitems:
    if item.col == c.index:
      item.width = width
      bs.dirty = true
      return
  bs.document.columnWidths.add XlColumnWidth(col: c.index, width: width)
  bs.dirty = true

proc range*(wb: Workbook, a1: string): Range =
  ## Range on the active (first) worksheet.
  wb.active.range(a1)

proc col*(wb: Workbook, name: string): Column =
  ## Column on the active (first) worksheet.
  wb.active.col(name)

proc freeze*(wb: Workbook, rows = 0, cols = 0) =
  ## Freeze panes on the active (first) worksheet.
  wb.active.freeze(rows, cols)
