## Unit tests for sheet and workbook protection.

import std/[os, options]
import ../../src/xl

block: # sheet protection legacy password round-trip
  let dir = getTempDir() / "xl-protection-test"
  createDir(dir)
  let path = dir / "sheet.xlsx"
  var wb = newWorkbook()
  discard wb.add("Sheet1")
  wb["Sheet1"].protection = XlSheetProtection(
    sheet: some(true),
    objects: some(true),
    scenarios: some(true),
    password: some("ABCD")
  )
  wb.save(path)

  let wb2 = load(path)
  let p = wb2["Sheet1"].protection
  doAssert p.sheet == some(true)
  doAssert p.objects == some(true)
  doAssert p.scenarios == some(true)
  doAssert p.password == some("ABCD")
  removeDir(dir)

block: # sheet protection modern hash attrs round-trip
  let dir = getTempDir() / "xl-protection-test2"
  createDir(dir)
  let path = dir / "sheet-modern.xlsx"
  var wb = newWorkbook()
  discard wb.add("Sheet1")
  wb["Sheet1"].protection = XlSheetProtection(
    sheet: some(true),
    algorithmName: some("SHA-512"),
    hashValue: some("hash"),
    saltValue: some("salt"),
    spinCount: some(100000)
  )
  wb.save(path)

  let wb2 = load(path)
  let p = wb2["Sheet1"].protection
  doAssert p.sheet == some(true)
  doAssert p.algorithmName == some("SHA-512")
  doAssert p.hashValue == some("hash")
  doAssert p.saltValue == some("salt")
  doAssert p.spinCount == some(100000)
  removeDir(dir)

block: # workbook protection round-trip
  let dir = getTempDir() / "xl-protection-test3"
  createDir(dir)
  let path = dir / "wb.xlsx"
  var wb = newWorkbook()
  discard wb.add("Sheet1")
  wb.protection = XlWorkbookProtection(
    lockStructure: some(true),
    lockWindows: some(false),
    workbookAlgorithmName: some("SHA-512"),
    workbookHashValue: some("h"),
    workbookSaltValue: some("s"),
    workbookSpinCount: some(100000)
  )
  wb.save(path)

  let wb2 = load(path)
  doAssert wb2.protection.lockStructure == some(true)
  doAssert wb2.protection.lockWindows == some(false)
  doAssert wb2.protection.workbookAlgorithmName == some("SHA-512")
  doAssert wb2.protection.workbookHashValue == some("h")
  doAssert wb2.protection.workbookSaltValue == some("s")
  doAssert wb2.protection.workbookSpinCount == some(100000)
  removeDir(dir)

echo "tprotection: ok"