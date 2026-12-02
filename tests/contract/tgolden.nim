## Executable golden tests for the public API frozen at the baseline commit.
##
## The baseline examples demonstrate the API but do not assert their results.
## This test derives assertions from those examples and from the baseline date
## test, then exercises the same public API through a save/load round trip.

import std/[options, os, times]
import ../../src/xl

proc collectedNames(workbook: XlWorkbook): seq[string] =
  for name in workbook.sheetNames:
    result.add name

proc assertExampleApi() =
  let path = getTempDir() / "xl-golden-contract.xlsx"
  var workbook = newWorkbook()
  var sheet = workbook.add("Api")

  # hello_world.nim: cell, index and range writing.
  sheet.cell("A1").value = "English:"
  sheet.cell(0, 1).value = "Hello"
  sheet["A2"].value = "Russian:"
  sheet[1, 1].value = "Здравствуйте"
  sheet.range("A3:A3").value = "Chinese:"
  sheet.range("B3", (2, 1)).value = "你好"
  sheet.range("A4:B4").value = ["Japanese:", "こんにちは"]
  sheet{"A6:J6"}.value = "merged"
  sheet{(5, 0), "J6"}.merge()

  # cell_referencing.nim: row, column and A1/R1C1-style shortcuts.
  sheet.row("4").cell("B").value = "B4"
  sheet.row(4).cell(1).value = "B5"
  sheet.col("C").cell("7").value = "C7"
  sheet.col(2).cell(7).value = "C8"
  var range = sheet.range("G2:N12")
  doAssert rcrc(range).name == "G2:N12"
  doAssert range.first.name == "G2"
  doAssert range.last.name == "N12"
  doAssert "C7".rc.name == "C7"
  doAssert rcrc("K8:L9").name == "K8:L9"

  # template.nim: formulas and cached values.
  sheet["D1"].formula = "SUM(A1:A2)"
  sheet["D1"].value = 0

  # hyperlink.nim and styles.nim: hyperlinks, fonts and number formats.
  sheet["E1"].hyperlink = "https://nim-lang.org/"
  sheet["E1"].value = "Nim Homepage"
  sheet["E1"].font = XlFont(
    color: XlColor(rgb: "ff0000"),
    bold: true,
    underline: "single",
    size: 12.0
  )
  sheet["G1"].numFmt = XlNumFmt(code: "yyyy-mm-dd")
  sheet["G1"].value = 40000.0

  # tutorial2.nim: collections apply styles to many cells.
  var bold = sheet.collection()
  bold.add sheet{"A1:B1"}
  bold.font = XlFont(bold: true)

  # merge_rich_string.nim and protection.nim: rich strings and protection.
  sheet["B6"].riches = {
    "This is ": XlFont(),
    "red": XlFont(color: XlColor(rgb: "FF0000"))
  }
  sheet["B7"].protection = XlProtection(locked: false)
  sheet.protect()

  # doc_properties.nim: document properties.
  workbook.properties = XlProperties(
    title: "Golden contract",
    subject: "Baseline API",
    creator: "xl",
    keywords: "golden,contract",
    description: "Baseline public API test",
    lastModifiedBy: "xl",
    created: "2024-07-13T02:33:11",
    modified: "2024-07-13T02:33:11",
    category: "Tests",
    contentStatus: "Nim",
    application: "Microsoft Excel",
    manager: "None",
    company: "https://nim-lang.org/"
  )

  workbook.save(path)

  let loaded = xl.load(path)
  doAssert collectedNames(loaded) == @["Api"]
  let loadedSheet = loaded.sheet("Api")

  doAssert loadedSheet.cell("A1").value == "English:"
  doAssert loadedSheet.cell("B1").value == "Hello"
  doAssert loadedSheet.cell("A2").value == "Russian:"
  doAssert loadedSheet.cell("B2").value == "Здравствуйте"
  doAssert loadedSheet.cell("A3").value == "Chinese:"
  doAssert loadedSheet.cell("B3").value == "你好"
  doAssert loadedSheet.cell("A4").value == "Japanese:"
  # The cell-referencing example rewrites B4 later in the same sheet.
  doAssert loadedSheet.cell("B4").value == "B4"
  doAssert loadedSheet.cell("A6").value == "merged"

  doAssert loadedSheet.row("4").cell("B").value == "B4"
  doAssert loadedSheet.row(4).cell(1).value == "B5"
  doAssert loadedSheet.col("C").cell("7").value == "C7"
  doAssert loadedSheet.col(2).cell(7).value == "C8"

  var mergedRanges: seq[string] = @[]
  for mergedRange in loadedSheet.merges:
    mergedRanges.add rcrc(mergedRange).name
  doAssert mergedRanges == @["A6:J6"]

  doAssert loadedSheet.cell("D1").formula == "SUM(A1:A2)"
  doAssert loadedSheet.cell("E1").hyperlink == "https://nim-lang.org/"
  doAssert loadedSheet.cell("E1").font.bold.get(false)
  doAssert loadedSheet.cell("G1").numFmt.code == "yyyy-mm-dd"
  doAssert loadedSheet.cell("G1").number == 40000.0
  doAssert loadedSheet.cell("A1").font.bold.get(false)

  doAssert loadedSheet.cell("B6").riches.len == 2
  doAssert loadedSheet.cell("B6").riches[1].text == "red"
  doAssert loadedSheet.cell("B7").protection.locked.get(true) == false
  doAssert loadedSheet.protection.sheet.get(false)

  doAssert loaded.properties.title == "Golden contract"
  doAssert loaded.properties.creator == "xl"
  doAssert loaded.properties.application == "Microsoft Excel"

  removeFile(path)

proc assertBaselineReadingExample() =
  let workbook = xl.load("examples/files/data.xlsx")
  doAssert collectedNames(workbook) == @["Sheet1"]
  let sheet = workbook.sheet("Sheet1")
  doAssert sheet.cell("A2").value == "Man-made object"
  doAssert sheet.cell("B2").value == "Nationality"
  doAssert sheet.cell("B3").value == "USSR"

proc assertBaselineDateTest() =
  # Conversion of tests/dates/tdates.nim at the baseline commit.
  let workbook = xl.load("tests/dates/dates.xlsx")
  let sheet = workbook.sheet(0)

  doAssert sheet.cell("A1").date == dateTime(2022, Month.mFeb, 12, 0, 0, 0, 0, local())
  doAssert sheet.cell("A2").date == dateTime(1945, Month.mDec, 25, 0, 0, 0, 0, local())
  doAssert sheet.cell("A3").date == dateTime(1995, Month.mApr, 1, 0, 0, 0, 0, local())
  doAssert sheet.cell("A4").date == dateTime(1900, Month.mJan, 11, 0, 0, 0, 0, local())
  doAssert sheet.cell("A5").date == dateTime(1900, Month.mMar, 3, 0, 0, 0, 0, local())
  doAssert sheet.cell("A7").date == dateTime(1900, Month.mMar, 3, 13, 0, 0, 0, local())

assertExampleApi()
assertBaselineReadingExample()
assertBaselineDateTest()
echo "tgolden: all contract checks passed"
