#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Public entry point for the constant-memory writer modules.
##
## Writer modules are added here as Phase 3 progresses. The legacy
## `XlWorkbook.save` API remains available and unchanged.

import writer/styles
export styles

runnableExamples:
  import std/options
  var registry = newFormatRegistry()
  doAssert registry.registerFormat(
    XlStyle(font: XlFont(bold: some(true)))) == 1
