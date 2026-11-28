## Integration tests for Phase 2, task 2.7: parallel per-sheet reading.
##
## The parallel API must produce exactly the same rows as the sequential reader
## for every worksheet, both with and without `--threads:on`. Tests also check
## the ready-made bounded summary and that worker failures are propagated to
## the caller only after all workers have been joined.

import std/[os, strutils]
import ../../src/xl/reader

const Fixture = "tests/fixtures/openpyxl/hidden_sheets.xlsx"

proc repoRoot(): string =
  result = currentSourcePath().splitPath.head / ".." / ".."
  normalizePath(result)

proc sheetCount(path: string): int =
  let reader = openReader(path)
  defer: reader.close()
  result = reader.count

proc rowLine(sheetIndex: int, row: XlStreamRow): string =
  result = $sheetIndex & ":" & $row.index
  for cell in row.cells:
    result.add ";" & cell.reference & "=" & $cell.kind & ":" & cell.value

proc collectSequential(path: string): seq[seq[string]] =
  let reader = openReader(path)
  defer: reader.close()
  result = newSeq[seq[string]](reader.count)
  for sheet in reader.sheets:
    for row in sheet.rows:
      result[sheet.index].add rowLine(sheet.index, row)

proc collectParallel(path: string, threads: int): seq[seq[string]] =
  var rows = new seq[seq[string]]
  rows[] = newSeq[seq[string]](sheetCount(path))

  proc collect(sheetIndex: int, row: XlStreamRow) {.gcsafe.} =
    rows[sheetIndex].add rowLine(sheetIndex, row)

  readSheetsParallel(path, collect, defaultReaderOptions(), threads)
  result = rows[]

proc testRowsMatch(root: string, threads: int) =
  let path = root / Fixture
  let expected = collectSequential(path)
  doAssert expected.len == 3, "fixture should contain three worksheets"
  for sheetRows in expected:
    doAssert sheetRows.len > 0, "fixture worksheets should contain rows"
  doAssert collectParallel(path, threads) == expected,
    "parallel rows differ from sequential rows with " & $threads & " workers"

proc testSummary(root: string) =
  let path = root / Fixture
  let expected = collectSequential(path)
  let items = summarizeSheetsParallel(path, defaultReaderOptions(), 3)
  doAssert items.len == expected.len
  for index, item in items:
    doAssert item.sheetIndex == index
    doAssert item.name.len > 0
    doAssert item.rows == expected[index].len
    doAssert item.cells > 0
    doAssert item.nonEmpty > 0
    doAssert item.checksum != 0'u64

proc testWorkerError(root: string) =
  var raised = false

  proc fail(sheetIndex: int, row: XlStreamRow) {.gcsafe.} =
    if sheetIndex == 1:
      raise newException(ValueError, "callback failed on sheet " & $sheetIndex)

  try:
    readSheetsParallel(root / Fixture, fail, defaultReaderOptions(), 3)
  except XlParallelError as exc:
    raised = true
    doAssert "callback failed on sheet 1" in exc.msg
    doAssert "sheet 1" in exc.msg
  doAssert raised, "worker failures must reach the caller"

when isMainModule:
  let root = repoRoot()
  testRowsMatch(root, 1)
  testRowsMatch(root, 3)
  testRowsMatch(root, 16)
  testSummary(root)
  testWorkerError(root)
  echo "tests/integration/tparallel.nim: OK"
