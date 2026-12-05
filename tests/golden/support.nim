## Support for golden scenarios (PLAN-V2, section 4.2).
##
## A scenario builds a workbook with the v2 editor and produces a normalized
## text snapshot: every non-empty cell of the used range with its value/formula,
## plus the merged ranges. `reportGolden` compares it with the stored
## `tests/golden/<name>.txt`.
##
## Golden files change only through `nimble golden --update` (explicit) and are
## reviewed in the diff.

import std/[algorithm, os, strutils]
import ../../src/xlsx/book/bookapi
import ../../src/xlsx/core/value

proc goldenRoot(): string =
  currentSourcePath().parentDir

proc normalizeNumber(value: float): string =
  if value == value.int.float:
    return $value.int
  $value

proc cellText(v: Value): string =
  case v.kind
  of xvkNumber: normalizeNumber(v.number)
  of xvkBoolean: (if v.boolean: "TRUE" else: "FALSE")
  of xvkText, xvkError: v.text
  of xvkDate: normalizeNumber(v.number)
  of xvkEmpty: ""

proc snapshot*(wb: Workbook): string =
  ## Normalized text snapshot of a workbook built with the v2 editor.
  var lines: seq[string]
  for i in 1 .. wb.sheetCount:
    let ws = wb[i]
    let (maxRow, maxCol) = ws.usedBounds
    lines.add "[" & ws.name & "]"
    var entries: seq[string]
    for row in 0 .. maxRow:
      for col in 0 .. maxCol:
        let cell = ws[row + 1, col + 1]
        let v = cell.value
        let formula = cell.formula
        if v.isEmpty and formula.len == 0:
          continue
        let text = if formula.len > 0: "=" & formula else: cellText(v)
        entries.add cell.refText & "\t" & text
    entries.sort()
    lines.add entries
    var mergeList = ws.merges
    mergeList.sort()
    for m in mergeList:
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
