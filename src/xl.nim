#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Public entry point for the `xl` package.
##
## The implementation still lives in `xl/legacy.nim`; this module re-exports
## its public API unchanged while the reader, writer and feature code is moved
## under `src/xl/` in later tasks.

import xl/legacy
export legacy

runnableExamples:
  import std/os
  let path = getTempDir() / "xl-public-entry.xlsx"
  var workbook = newWorkbook()
  discard workbook.add("Sheet1")
  workbook.save(path)
