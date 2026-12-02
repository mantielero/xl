#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Formula evaluator for the `xl` library, packaged separately.
##
## `xl_calc` builds on the read-only formula parser in `xl/formula/parser`. It
## provides value types and coercions (`xl_calc/values`), an evaluator that walks
## the AST (`xl_calc/eval`), and a cell dependency graph (`xl_calc/deps`).
##
## It is not part of the `xl` core: depend on this package only when you need to
## compute formula results in Nim rather than in Excel.

import xl_calc/values
export values
import xl_calc/eval
export eval
import xl_calc/deps
export deps

runnableExamples:
  doAssert evaluateFormula("1+2*3").number == 7
  doAssert evaluateFormula("SUM(1,2,3)").number == 6
  doAssert evaluateFormula("IF(2>1,\"yes\",\"no\")").text == "yes"
