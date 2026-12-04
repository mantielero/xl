#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Conversions between the public `Value` and the model's `XlCellValue`.

import ../core/value
import ./model

proc toModelValue*(value: Value): XlCellValue =
  ## Convert a public `Value` into a model cell value.
  ##
  ## Dates keep their serial in `number` and get `xckDate` so the facade can
  ## assign a date number format on write.
  case value.kind
  of xvkEmpty:
    XlCellValue(kind: xckEmpty, stringIndex: -1)
  of xvkNumber:
    XlCellValue(kind: xckNumber, number: value.number, stringIndex: -1)
  of xvkDate:
    XlCellValue(kind: xckDate, number: value.number, stringIndex: -1)
  of xvkText:
    XlCellValue(kind: xckInlineString, text: value.text, stringIndex: -1)
  of xvkBoolean:
    XlCellValue(kind: xckBoolean, boolean: value.boolean, stringIndex: -1)
  of xvkError:
    XlCellValue(kind: xckError, text: value.errorText, stringIndex: -1)

proc toPublicValue*(cell: XlCellValue, sharedStrings: seq[string] = @[]): Value =
  ## Convert a model cell value into a public `Value`. Shared-string cells are
  ## resolved through `sharedStrings` when provided.
  case cell.kind
  of xckEmpty:
    emptyValue()
  of xckNumber:
    numberValue(cell.number)
  of xckDate:
    Value(kind: xvkDate, number: cell.number)
  of xckSharedString:
    if cell.stringIndex >= 0 and cell.stringIndex < sharedStrings.len:
      textValue(sharedStrings[cell.stringIndex])
    else:
      textValue("")
  of xckInlineString:
    textValue(cell.text)
  of xckBoolean:
    boolValue(cell.boolean)
  of xckError:
    errorValue(cell.text)
