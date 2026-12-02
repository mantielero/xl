#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Public entry point for the `xl` package.
##
## The original implementation lives in `xl/legacy.nim` and keeps its public
## API unchanged. Streaming reads are available from `xl/reader`; more reader,
## writer and feature modules will be re-exported here as they are added.

import xl/legacy
export legacy
import xl/reader
export reader
import xl/writer
export writer
import xl/typemap
export typemap
import xl/util/autofit
export autofit
import xl/richtext
export richtext
import xl/styles
export styles
import xl/features/imagedims
export imagedims
import xl/offcrypto
export offcrypto
import xl/protection
export protection
import xl/formula/refs
export refs
import xl/formula/future
export future
import xl/formula/parser
export parser

runnableExamples:
  import std/os
  let path = getTempDir() / "xl-public-entry.xlsx"
  var workbook = newWorkbook()
  discard workbook.add("Sheet1")
  workbook.save(path)
