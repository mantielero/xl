#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Streaming reader entry point.
##
## This module is additive: the original `xl.load` API is unchanged. Use
## `openReader` when worksheets should be consumed row by row with bounded
## memory instead of being parsed into the workbook model.
##
## Formula cells expose their type, range, `si` index, expanded text and cached
## result. Shared formulas are translated from the master cell to each owning
## cell; array formulas keep their `ref` range on the master cell.

import reader/stream
export stream

runnableExamples:
  let reader = openReader("examples/files/data.xlsx")
  defer: reader.close()
  for row in reader.sheet(0).rows:
    for cell in row.cells:
      if not cell.isEmpty:
        discard cell.value

  # Use `ssmLazy` or `ssmMmap` when sharedStrings should not be kept in memory.
  let lazy = openReader("examples/files/data.xlsx",
                        XlReaderOptions(sharedStrings: ssmLazy))
  defer: lazy.close()
  for row in lazy.sheet(0).rows:
    discard row.number

  # Styled numeric cells are returned as dates. Conversion is always UTC,
  # whether the source is a serial number or an ISO `t="d"` value.
  let dates = openReader("examples/files/data.xlsx")
  defer: dates.close()
  for row in dates.sheet(0).rows:
    let cell = row.cells[0]
    if cell.kind == sctDate:
      discard cell.dateTimeValue
      discard cell.timeValue

  # Formula metadata is available without evaluating the formula. Shared
  # formulas are already expanded for the cell being read.
  let formulas = openReader("examples/files/data.xlsx")
  defer: formulas.close()
  for row in formulas.sheet(0).rows:
    for cell in row.cells:
      if cell.hasFormula:
        discard cell.formula
        discard cell.formulaType
        discard cell.formulaRef
        discard cell.sharedIndex
        discard cell.cachedValue
