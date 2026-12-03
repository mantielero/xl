#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Public entry point for the `xl` package.
##
## `import xl` re-exports the whole public API:
##
## - `xl/legacy` — the original DOM-based reader/writer (`newWorkbook`, `load`,
##   `XlCell`, styles, ranges, merges, insert/delete rows and columns, ...);
## - `xl/reader` — the streaming reader (`openReader`, `sheet.rows`);
## - `xl/writer` — the constant-memory streaming writer (`openStreamingWriter`,
##   `writeRow`, `close`);
## - `xl/typemap` — `toSheet`/`fromSheet` typed mapping;
## - `xl/richtext`, `xl/styles`, `xl/protection` — rich strings, the style
##   document and protection hash helpers;
## - `xl/formula/refs`, `xl/formula/future`, `xl/formula/parser` — A1 reference
##   rewriting, `_xlfn.`/`_xlws.`/`_xlpm.` qualification and the formula
##   tokenizer/parser;
## - `xl/zipio`, `xl/opc`, `xl/offcrypto` — ZIP, OPC and MS-OFFCRYPTO layers.
##
## Formula evaluation is a separate package, `xl_calc`.

import xl/core/errors
export errors
import xl/core/style
export style
import xl/core/refs
export refs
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
