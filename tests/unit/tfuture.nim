## Unit tests for Phase 7.2 modern-function prefixes.

import ../../src/xlsx/formula/future

block: # namespace classification
  doAssert functionNamespace("XLOOKUP") == xfnFuture
  doAssert functionNamespace("xlookup") == xfnFuture
  doAssert functionNamespace("FILTER") == xfnXlws
  doAssert functionNamespace("SORT") == xfnXlws
  doAssert functionNamespace("FILTERXML") == xfnFuture
  doAssert functionNamespace("TAKE") == xfnFuture
  doAssert functionNamespace("SUM") == xfnNone
  doAssert functionNamespace("VLOOKUP") == xfnNone

block: # prefixes
  doAssert prefixFor(xfnNone) == ""
  doAssert prefixFor(xfnFuture) == "_xlfn."
  doAssert prefixFor(xfnXlws) == "_xlfn._xlws."
  doAssert prefixFor(xfnXlpm) == "_xlpm."

block: # qualifyFormula prefixes calls
  doAssert qualifyFormula("=XLOOKUP(A1,B1,C1)") == "=_xlfn.XLOOKUP(A1,B1,C1)"
  doAssert qualifyFormula("=FILTER(A1:A3,B1:B3>0)") ==
    "=_xlfn._xlws.FILTER(A1:A3,B1:B3>0)"
  doAssert qualifyFormula("=SORT(A1:A3)") == "=_xlfn._xlws.SORT(A1:A3)"
  doAssert qualifyFormula("=SUM(STDEV.S(A1:A9))") ==
    "=SUM(_xlfn.STDEV.S(A1:A9))"
  doAssert qualifyFormula("=TEXTJOIN(\",\",TRUE,A1:A3)") ==
    "=_xlfn.TEXTJOIN(\",\",TRUE,A1:A3)"

block: # already-prefixed names are untouched
  doAssert qualifyFormula("=_xlfn.XLOOKUP(A1,B1,C1)") ==
    "=_xlfn.XLOOKUP(A1,B1,C1)"
  doAssert qualifyFormula("=_xlfn._xlws.FILTER(A1:A3,B1:B3>0)") ==
    "=_xlfn._xlws.FILTER(A1:A3,B1:B3>0)"
  doAssert qualifyFormula("=_xlfn.STDEV.S(A1:A9)") == "=_xlfn.STDEV.S(A1:A9)"

block: # only function calls (name followed by '(') are prefixed
  doAssert qualifyFormula("=XLOOKUP") == "=XLOOKUP"
  doAssert qualifyFormula("=A1+TAKE") == "=A1+TAKE"
  doAssert qualifyFormula("=SUM(TAKE(A1:A3),TAKE(B1:B3))") ==
    "=SUM(_xlfn.TAKE(A1:A3),_xlfn.TAKE(B1:B3))"

block: # strings, quoted sheet names and structured references are preserved
  doAssert qualifyFormula("=\"XLOOKUP(A1)\"") == "=\"XLOOKUP(A1)\""
  doAssert qualifyFormula("='XLOOKUP'!A1") == "='XLOOKUP'!A1"
  doAssert qualifyFormula("=Table1[XLOOKUP]") == "=Table1[XLOOKUP]"

block: # mixed formula with all kinds
  doAssert qualifyFormula("=IFERROR(XLOOKUP(FILTER(A1:A9,B1:B9>0),C1:C9),0)") ==
    "=IFERROR(_xlfn.XLOOKUP(_xlfn._xlws.FILTER(A1:A9,B1:B9>0),C1:C9),0)"

block: # LAMBDA parameters take an _xlpm. prefix
  doAssert qualifyLambdaParameters("temp*2", ["temp"]) == "_xlpm.temp*2"
  doAssert qualifyLambdaParameters("_xlpm.temp*2", ["temp"]) == "_xlpm.temp*2"
  doAssert qualifyLambdaParameters("\"temp\"&temp", ["temp"]) ==
    "\"temp\"&_xlpm.temp"

echo "tfuture: ok"
