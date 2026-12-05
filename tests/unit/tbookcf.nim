## Unit tests for the v2 facade, phase 4 block 5b: conditional formatting.

import std/[os, strutils]
import ../../src/xlsx/core/value
import ../../src/xlsx/book/bookapi
import ../../src/xlsx/zipio

proc sheetXml(path: string): string =
  let z = openZip(path)
  try: z.readEntry("xl/worksheets/sheet1.xml")
  finally: z.close()

block: # color scale, data bar, icon set and expression rules
  let path = getTempDir() / "xl-cf-mix.xlsx"
  var wb = newWorkbook()
  let ws = wb.active
  for i in 1 .. 5: ws["A" & $i] = i.float
  ws.conditionalFormat("A1:A5",
    [colorScaleRule("", "50", "", "FFF8696B", "FFFFEB84", "FF63BE7B")])
  ws.conditionalFormat("C1:C5", [dataBarRule("FF638EC6")])
  ws.conditionalFormat("D1:D5", [iconSetRule("3TrafficLights1")])
  ws.conditionalFormat("E1:E5", [expressionRule("MOD(E1,2)=0", 0)])
  wb.save(path)
  wb.close()
  let xml = sheetXml(path)
  doAssert "<conditionalFormatting sqref=\"A1:A5\">" in xml
  doAssert "<cfvo type=\"percent\" val=\"50\"/>" in xml
  doAssert "<color rgb=\"FFF8696B\"/>" in xml
  doAssert "<dataBar>" in xml
  doAssert "iconSet=\"3TrafficLights1\"" in xml
  doAssert "<formula>MOD(E1,2)=0</formula>" in xml
  removeFile(path)

block: # cellIs rule keeps operator and formula
  let path = getTempDir() / "xl-cf-cellis.xlsx"
  var wb = newWorkbook()
  wb.active.conditionalFormat("B1:B5", [cellIsRule(xcfoGreaterThan, "3", 0, 1)])
  wb.save(path)
  wb.close()
  let xml = sheetXml(path)
  doAssert "type=\"cellIs\"" in xml
  doAssert "operator=\"greaterThan\"" in xml
  doAssert "priority=\"1\"" in xml
  doAssert "<formula>3</formula>" in xml
  removeFile(path)

block: # future functions are qualified in CF formulas
  let path = getTempDir() / "xl-cf-xlfn.xlsx"
  var wb = newWorkbook()
  wb.active.conditionalFormat("F1:F5", [expressionRule("ISNUMBER(XMATCH(F1,A:A))", 0)])
  wb.save(path)
  wb.close()
  doAssert "_xlfn.XMATCH(F1,A:A)" in sheetXml(path)
  removeFile(path)

block: # multiple rules in one block
  let path = getTempDir() / "xl-cf-multi.xlsx"
  var wb = newWorkbook()
  wb.active.conditionalFormat("A1:A2",
    [cellIsRule(xcfoLessThan, "0", 1, 1), cellIsRule(xcfoGreaterThan, "10", 2)])
  wb.save(path)
  wb.close()
  let xml = sheetXml(path)
  doAssert xml.count("<cfRule ") == 2
  removeFile(path)

echo "tbookcf: ok"
