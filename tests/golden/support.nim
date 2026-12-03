## Support for legacy golden scenarios (PLAN-V2, section 4.2).
##
## A scenario builds a workbook with the legacy editor (the oracle) and produces
## a normalized text snapshot: every non-empty cell of the used range with its
## value/formula, plus the merged ranges. `writeGolden` stores it
## under `tests/golden/<name>.txt`; `checkGolden` compares a freshly produced
## snapshot with the stored one.
##
## Golden files change only through `nimble golden --update` (explicit) and are
## reviewed in the diff.

import std/[algorithm, os, strutils]
import ../../src/xl

proc goldenRoot(): string =
  currentSourcePath().parentDir

proc normalizeNumber(value: float): string =
  if value == value.int.float:
    return $value.int
  $value

proc cellText(cell: XlCell): string =
  if cell.formula.len > 0:
    "=" & cell.formula
  elif cell.isNumber:
    normalizeNumber(cell.number)
  else:
    cell.value

proc snapshot*(wb: XlWorkbook): string =
  ## Normalized text snapshot of a workbook built with the legacy editor.
  var lines: seq[string]
  for name in wb.sheetNames:
    let ws = wb[name]
    lines.add "[" & ws.name & "]"
    var entries: seq[string]
    if not ws.isEmpty:
      for row in ws.first.row .. ws.last.row:
        for col in ws.first.col .. ws.last.col:
          let cell = ws[(row, col)]
          if cell.value.len == 0 and cell.formula.len == 0:
            continue
          entries.add cell.name & "\t" & cellText(cell)
    entries.sort()
    lines.add entries
    var merges: seq[string]
    for r in ws.merges:
      merges.add rcrc(r).name
    merges.sort()
    for m in merges:
      lines.add "merge\t" & m
  lines.join("\n") & "\n"

proc writeGolden*(name, content: string) =
  writeFile(goldenRoot() / (name & ".txt"), content)

proc readGolden*(name: string): string =
  readFile(goldenRoot() / (name & ".txt"))

proc checkGolden*(name, actual: string): bool =
  let path = goldenRoot() / (name & ".txt")
  fileExists(path) and readFile(path) == actual

proc updateMode*(): bool =
  "--update" in commandLineParams()

proc reportGolden*(name, actual: string) =
  ## In update mode, rewrite the golden; otherwise assert it matches.
  if updateMode():
    writeGolden(name, actual)
    echo "golden updated: ", name
  else:
    doAssert checkGolden(name, actual),
      "golden mismatch: " & name & " (run `nimble golden --update`)"
