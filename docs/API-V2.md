# API v2 (draft, target for 2.0.0)

This document freezes the public surface of the v2 API. It is authored in phase 0
and only changes with an entry in `docs/DECISIONS.md`.

Conventions:

- Indices are **1-based** (`(row, col)`), matching Excel and A1 references
  (`ws[3, 2]` is `B3`).
- `import xl` re-exports `core` + `book` + `stream`.
- No compatibility shim with v1: see `docs/MIGRATING.md`.
- Style values are immutable and combine with `+`.
- Errors: `XlError` → `XlFormatError`, `XlLimitError`, `XlPasswordError`,
  `XlIoError`.

## Core types (`xl/core`)

```nim
type
  Ref* = object          ## A1/R1C1 reference and ranges
    # ...
  Value* = object        ## discriminant: empty/number/text/bool/date/error
  Style*, Font*, Fill*, Border*, Align*, NumFmt*, Color*   ## immutable style values
  XlError* = object of CatchableError
  XlFormatError*, XlLimitError*, XlPasswordError*, XlIoError* = object of XlError
```

## Book API (`xl/book`) — create, read and edit

```nim
proc newWorkbook*(): Workbook
proc openWorkbook*(path: string, password = ""): Workbook
proc addSheet*(wb: Workbook, name: string): Sheet
proc `[]`*(wb: Workbook, name: string | int): Sheet
proc active*(wb: Workbook): Sheet
proc sheets*(wb: Workbook): seq[Sheet]
proc save*(wb: Workbook, path = "")          # "" -> save in place (atomic)
proc close*(wb: Workbook)

proc `[]=`*(ws: Sheet, ref: string, v: Value)
proc `[]=`*[T](ws: Sheet, rc: (int, int), v: T)   # 1-based
proc `[]`*(ws: Sheet, ref: string): Cell
proc append*(ws: Sheet, values: varargs[Value])
proc range*(ws: Sheet, a1: string): Range
proc style*(bold = false, fill = ""; border = BorderStyle.none;
            align = AlignStyle.left; numFmt = ""): Style
proc `+`*(a, b: Style): Style

proc merge*(r: Range)
proc freeze*(ws: Sheet, rows = 0, cols = 0)
proc col*(ws: Sheet, name: string): Column
proc `width=`*(c: Column, v: float)
proc insertRows*(ws: Sheet, at, count = 1)
proc deleteCols*(ws: Sheet, cols: string)
proc copyTo*(r: Range, target: string)
proc moveTo*(r: Range, target: string)

proc writeObjects*[T](ws: Sheet, at: string, items: seq[T], header = true)
proc readObjects*[T](ws: Sheet, at: string, header = true): seq[T]
```

## Streaming API (`xl/stream`) — constant memory

```nim
proc streamWriter*(path: string): StreamWriter
proc addSheet*(w: StreamWriter, name: string): StreamSheet
proc append*(s: StreamSheet, values: varargs[Value])
proc close*(w: StreamWriter)

iterator streamRows*(path: string, sheet = ""): StreamRow
proc `[]`*(row: StreamRow, col: int): Cell          # 1-based
```

The streaming types expose no editing operations: attempts to edit a streamed
workbook do not compile, rather than failing at runtime.
