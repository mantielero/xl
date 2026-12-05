## Differential read tests for the v2 editor (supersedes the legacy task 0.4).
##
## `tests/fixtures/reference.json` is precomputed with calamine 0.38 and
## openpyxl 3.1.5. This test opens every fixture with `openWorkbook` and compares
## each reference cell. Unlike the old baseline test, no curated differences are
## allowed: the v2 reader must match every reference value (dates may be given
## as ISO text or as a serial).

import std/[json, math, os, strutils, times]
import ../../src/xlsx/book/bookapi
import ../../src/xlsx/core/value

proc closeTo(left, right: float): bool =
  abs(left - right) <= 1e-9 * max(1.0, abs(right))

proc normalizeNewlines(s: string): string =
  ## Reference readers normalise CRLF/CR to LF in cell text.
  result = s.replace("\r\n", "\n").replace("\r", "\n")

proc expectedText(node: JsonNode): string =
  if node.hasKey("text"): node["text"].getStr("") else: ""

proc cellMatches(expected: JsonNode, v: Value): bool =
  case expected["kind"].getStr
  of "number":
    v.isNumber and closeTo(v.asFloat, expected["number"].getFloat)
  of "date":
    v.isNumber and closeTo(v.asFloat, expected["number"].getFloat)
  of "dateIso":
    # Accept the ISO date as text or as a serial that maps back to it.
    if v.isText:
      normalizeNewlines(v.asString) == expected["text"].getStr
    elif v.isNumber:
      let serial = v.asFloat
      let dt = fromUnix(int64((serial - 25569.0) * 86400.0)).utc
      dt.format("yyyy-MM-dd") == expected["text"].getStr
    else:
      false
  of "boolean":
    v.asString.toUpperAscii == expected["text"].getStr
  else:
    normalizeNewlines(v.asString) == normalizeNewlines(expectedText(expected))

proc run(referencePath: string) =
  let reference = parseFile(referencePath)
  if reference["schemaVersion"].getInt != 1:
    raise newException(ValueError, "unsupported reference schema")
  var
    checkedCells = 0
    checkedSheets = 0
    failures = 0

  for fixture in reference["fixtures"]:
    let path = fixture["path"].getStr
    if not fileExists(path):
      raise newException(ValueError, "missing fixture: " & path)
    let wb = openWorkbook(path)
    try:
      for expectedSheet in fixture["expected"]["sheets"]:
        let sheetName = expectedSheet["name"].getStr
        let sheet = wb[sheetName]
        inc checkedSheets
        for cellName, expectedCell in expectedSheet["cells"]:
          inc checkedCells
          let actual = sheet[cellName].value
          if not cellMatches(expectedCell, actual):
            inc failures
            if failures <= 20:
              echo "difference: ", path, "/", sheetName, "!", cellName,
                " expected ", expectedCell["kind"].getStr, "=",
                expectedText(expectedCell), " got ", actual.kind, "=",
                actual.asString
    finally:
      wb.close()

  if failures > 0:
    raise newException(ValueError, $failures & " cell differences")
  echo "tdifferential: ", reference["fixtures"].len, " fixtures, ",
    checkedSheets, " sheets, ", checkedCells, " cells, all match"

when isMainModule:
  var root = currentSourcePath().splitPath.head / ".." / ".."
  normalizePath(root)
  run(root / "tests" / "fixtures" / "reference.json")
