# xl_calc

Formula evaluator for the [`xl`](../) library, packaged separately.

`xl_calc` builds on the read-only formula parser in `xl/formula/parser` and adds:

- `xl_calc/values` — `XlValue` (empty, number, string, boolean, error, array),
  Excel error codes and coercions (`toNumber`, `toText`, `toBool`, `compare`).
- `xl_calc/eval` — `evaluate(tree, context)` and `evaluateFormula(text, context)`
  with an arithmetic/logic/text/math function library (`SUM`, `AVERAGE`, `MIN`,
  `MAX`, `COUNT`, `COUNTA`, `ABS`, `SQRT`, `ROUND`, `INT`, `MOD`, `SIGN`, `IF`,
  `AND`, `OR`, `NOT`, `CONCAT`, `LEN`, `UPPER`, `LOWER`, `TRIM`, `NA`,
  `ISERROR`, `ISNUMBER`, `ISTEXT`, `ISBLANK`, `IFERROR`).
- `xl_calc/deps` — `formulaReferences`, `DependencyGraph` and
  `topologicalOrder` for recalculation order and cycle detection.

Cell and name lookup is provided by `XlCalcContext.resolveCell`,
`resolveRange` and `resolveName`, so the evaluator is independent of the
workbook model.

```nim
import xl_calc

doAssert evaluateFormula("1+2*3").number == 7
doAssert evaluateFormula("SUM(1,2,3)").number == 6
doAssert evaluateFormula("IF(2>1,\"yes\",\"no\")").text == "yes"
```

This is **not** a full Excel engine: it implements a core function set and does
not evaluate every built-in function or array-spill semantics. It is out of the
`xl` core on purpose; depend on it only when you need to compute results in Nim.

## Tests

From this directory, with the sibling `xl` checkout available at `../src`:

```bash
nimble test
```
