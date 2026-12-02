## Differential read tests for Phase 0, task 0.4.
##
## `tests/fixtures/reference.json` is precomputed with calamine 0.38 and
## openpyxl 3.1.5. `tests/fixtures/differential_expectations.json` records the
## source disagreements and the baseline `xl` gaps that are knowingly allowed.
## Every recorded gap must occur exactly once; any other difference fails.

import std/[json, math, os, strutils, tables]
import ../../src/xl

type
  FixtureKey = tuple[path, sheet, cell: string]
  SheetKey = tuple[path, sheet: string]
  Expectations = tuple[loads: Table[string, JsonNode],
                       sheets: Table[SheetKey, JsonNode],
                       cells: Table[FixtureKey, JsonNode]]

proc closeTo(left, right: float): bool =
  abs(left - right) <= 1e-12 * max(1.0, abs(right))

proc optionalText(node: JsonNode): string =
  if node.hasKey("text"): node["text"].getStr("") else: ""

proc expectedText(expected: JsonNode): string =
  case expected["kind"].getStr
  of "date": $expected["number"].getFloat
  else: optionalText(expected)

proc cellMatches(expected: JsonNode, cell: XlCell): bool =
  case expected["kind"].getStr
  of "number", "date":
    if not cell.isNumber:
      return false
    try:
      closeTo(parseFloat(cell.value), expected["number"].getFloat)
    except ValueError:
      false
  of "boolean":
    cell.value.toUpperAscii == expected["text"].getStr
  else:
    cell.value == optionalText(expected)

proc key(path, sheet, cell: string): FixtureKey = (path, sheet, cell)
proc key(path, sheet: string): SheetKey = (path, sheet)

proc arrayField(node: JsonNode, name: string): JsonNode =
  if node.hasKey(name): node[name] else: newJArray()

proc requireMatch(matched: var Table[FixtureKey, bool], k: FixtureKey) =
  if not matched.hasKey(k):
    raise newException(ValueError, "stale cell difference expectation: " & $k)
  if matched[k]:
    raise newException(ValueError, "duplicate cell difference expectation: " & $k)
  matched[k] = true

proc requireMatch(matched: var Table[SheetKey, bool], k: SheetKey) =
  if not matched.hasKey(k):
    raise newException(ValueError, "stale sheet failure expectation: " & $k)
  if matched[k]:
    raise newException(ValueError, "duplicate sheet failure expectation: " & $k)
  matched[k] = true

proc requireMatch(matched: var Table[string, bool], k: string) =
  if not matched.hasKey(k):
    raise newException(ValueError, "stale load failure expectation: " & k)
  if matched[k]:
    raise newException(ValueError, "duplicate load failure expectation: " & k)
  matched[k] = true

proc loadExpectations(path: string): Expectations =
  let data = parseFile(path)
  if data["schemaVersion"].getInt != 1:
    raise newException(ValueError, "unsupported expectations schema")

  for item in arrayField(data, "loadFailures"):
    result.loads[item["path"].getStr] = item

  for item in arrayField(data, "sheetFailures"):
    result.sheets[key(item["path"].getStr, item["sheet"].getStr)] = item

  for item in arrayField(data, "cellDifferences"):
    result.cells[key(item["path"].getStr, item["sheet"].getStr,
                     item["cell"].getStr)] = item

proc run(referencePath, expectationsPath: string) =
  let reference = parseFile(referencePath)
  if reference["schemaVersion"].getInt != 1:
    raise newException(ValueError, "unsupported reference schema")

  let expected = loadExpectations(expectationsPath)
  var
    matchedLoads: Table[string, bool]
    matchedSheets: Table[SheetKey, bool]
    matchedCells: Table[FixtureKey, bool]
    checkedCells = 0

  for k in expected.sheets.keys: matchedSheets[k] = false
  for k in expected.cells.keys: matchedCells[k] = false
  for k in expected.loads.keys: matchedLoads[k] = false

  for fixture in reference["fixtures"]:
    let path = fixture["path"].getStr
    if not fileExists(path):
      raise newException(ValueError, "missing fixture: " & path)

    var workbook: XlWorkbook
    try:
      workbook = xl.load(path)
    except CatchableError as e:
      if not expected.loads.hasKey(path):
        raise newException(ValueError, "unexpected load failure: " & path & ": " & e.msg)
      if expected.loads[path]["error"].getStr != e.msg:
        raise newException(ValueError,
          "load failure changed: " & path & ": expected " &
          expected.loads[path]["error"].getStr & ", got " & e.msg)
      matchedLoads.requireMatch(path)
      continue

    if matchedLoads.hasKey(path):
      raise newException(ValueError,
        "expected load failure did not occur: " & path & ": " &
        expected.loads[path]["reason"].getStr)

    for expectedSheet in fixture["expected"]["sheets"]:
      let sheetName = expectedSheet["name"].getStr
      let sheetKey = key(path, sheetName)

      var sheet: XlSheet
      try:
        sheet = workbook.sheet(sheetName)
      except CatchableError as e:
        if not expected.sheets.hasKey(sheetKey):
          raise newException(ValueError,
            "unexpected sheet failure: " & path & "/" & sheetName & ": " & e.msg)
        if expected.sheets[sheetKey]["error"].getStr != e.msg:
          raise newException(ValueError,
            "sheet failure changed: " & path & "/" & sheetName &
            ": expected " & expected.sheets[sheetKey]["error"].getStr &
            ", got " & e.msg)
        matchedSheets.requireMatch(sheetKey)
        continue

      if matchedSheets.hasKey(sheetKey):
        raise newException(ValueError,
          "expected sheet failure did not occur: " & path & "/" & sheetName)

      for cellName, expectedCell in expectedSheet["cells"]:
        let cellKey = key(path, sheetName, cellName)
        let actual = sheet.cell(cellName)
        inc checkedCells

        if cellMatches(expectedCell, actual):
          if expected.cells.hasKey(cellKey):
            raise newException(ValueError,
              "expected cell difference no longer occurs: " & $cellKey)
          continue

        if not expected.cells.hasKey(cellKey):
          raise newException(ValueError,
            "unexpected cell difference: " & $cellKey &
            ": expected " & expectedText(expectedCell) & ", got " & actual.value)

        let recorded = expected.cells[cellKey]
        if recorded["expected"].getStr != expectedText(expectedCell) or
            recorded["observed"].getStr != actual.value:
          raise newException(ValueError,
            "cell difference changed: " & $cellKey &
            ": expected " & recorded["expected"].getStr & "/" &
            recorded["observed"].getStr & ", got " &
            expectedText(expectedCell) & "/" & actual.value)
        matchedCells.requireMatch(cellKey)

  for k in matchedLoads.keys:
    if not matchedLoads[k]:
      raise newException(ValueError, "stale load failure expectation: " & k)
  for k in matchedSheets.keys:
    if not matchedSheets[k]:
      raise newException(ValueError, "stale sheet failure expectation: " & $k)
  for k in matchedCells.keys:
    if not matchedCells[k]:
      raise newException(ValueError, "stale cell difference expectation: " & $k)

  echo "tdifferential: ", reference["fixtures"].len, " fixtures, ",
    checkedCells, " cells, ", matchedLoads.len, " load failures, ",
    matchedSheets.len, " sheet failures, ", matchedCells.len,
    " curated cell differences"

when isMainModule:
  var root = currentSourcePath().splitPath.head / ".." / ".."
  normalizePath(root)
  run(root / "tests" / "fixtures" / "reference.json",
      root / "tests" / "fixtures" / "differential_expectations.json")
