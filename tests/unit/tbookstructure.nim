## Unit tests for the v2 facade, phase 4 block 3: sheet structure.

import std/[os, strutils]
import ../../src/xlsx/core/value
import ../../src/xlsx/book/bookapi
import ../../src/xlsx/zipio

proc sheetXml(path: string): string =
  let z = openZip(path)
  try: z.readEntry("xl/worksheets/sheet1.xml")
  finally: z.close()

block: # dimension covers the used range
  let path = getTempDir() / "xl-str-dim.xlsx"
  var wb = newWorkbook()
  wb.active["A1"] = "a"
  wb.active["C5"] = 9
  wb.save(path)
  wb.close()
  doAssert "<dimension ref=\"A1:C5\"/>" in sheetXml(path)
  removeFile(path)

block: # row height, hidden and outline level
  let path = getTempDir() / "xl-str-rows.xlsx"
  var wb = newWorkbook()
  let ws = wb.active
  ws["A1"] = 1
  ws.row(1).height = 30.0
  ws.row(2).hidden = true
  ws.row(3).outlineLevel = 1
  wb.save(path)
  wb.close()
  let xml = sheetXml(path)
  doAssert "ht=\"30.0\" customHeight=\"1\"" in xml
  doAssert "hidden=\"1\"" in xml
  doAssert "outlineLevel=\"1\"" in xml
  # The option-only row 3 is still emitted.
  doAssert "<row r=\"3\" outlineLevel=\"1\">" in xml
  removeFile(path)

block: # column hidden and outline level
  let path = getTempDir() / "xl-str-cols.xlsx"
  var wb = newWorkbook()
  let ws = wb.active
  ws["A1"] = 1
  ws.col("B").hidden = true
  ws.col("C").outlineLevel = 2
  ws.col("D").width = 12.0
  wb.save(path)
  wb.close()
  let xml = sheetXml(path)
  doAssert "<col min=\"2\" max=\"2\" hidden=\"1\"/>" in xml
  doAssert "<col min=\"3\" max=\"3\" outlineLevel=\"2\"/>" in xml
  doAssert "width=\"12.0\" customWidth=\"1\"" in xml
  removeFile(path)

block: # structural features survive a save/open round-trip
  let path = getTempDir() / "xl-str-rt.xlsx"
  var wb = newWorkbook()
  let ws = wb.active
  ws.append("a", "b", "c")
  ws.row(1).height = 20.0
  ws.col("A").width = 30.0
  wb.save(path)
  wb.close()
  doAssert "ht=\"20.0\"" in sheetXml(path)
  var wb2 = openWorkbook(path)
  doAssert wb2.active["C1"].value.asString == "c"
  wb2.close()
  removeFile(path)

echo "tbookstructure: ok"
