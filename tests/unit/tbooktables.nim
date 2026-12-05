## Unit tests for the v2 facade, phase 4 block 5b-1: worksheet tables.

import std/[os, strutils]
import ../../src/xlsx/core/value
import ../../src/xlsx/book/bookapi
import ../../src/xlsx/zipio

block: # a table writes tableN.xml, its rels, content type and tableParts
  let path = getTempDir() / "xl-tbl-basic.xlsx"
  var wb = newWorkbook()
  let ws = wb.active
  ws.append("Name", "Score")
  ws.append("A", "1")
  ws.append("B", "2")
  ws.addTable("A1:B3", "People", ["Name", "Score"])
  wb.save(path)
  wb.close()

  let z = openZip(path)
  try:
    doAssert z.hasEntry("xl/tables/table1.xml")
    doAssert z.hasEntry("xl/worksheets/_rels/sheet1.xml.rels")
    let table = z.readEntry("xl/tables/table1.xml")
    doAssert "name=\"People\"" in table
    doAssert "ref=\"A1:B3\"" in table
    doAssert "<tableColumns count=\"2\">" in table
    doAssert "<tableColumn id=\"1\" name=\"Name\"/>" in table
    doAssert "<tableColumn id=\"2\" name=\"Score\"/>" in table
    doAssert "TableStyleMedium9" in table
    let sheet = z.readEntry("xl/worksheets/sheet1.xml")
    doAssert "<tableParts count=\"1\"" in sheet
    doAssert "<tablePart r:id=\"rId1\"/>" in sheet
    let rels = z.readEntry("xl/worksheets/_rels/sheet1.xml.rels")
    doAssert "/relationships/table" in rels
    doAssert "Target=\"../tables/table1.xml\"" in rels
    let types = z.readEntry("[Content_Types].xml")
    doAssert "/xl/tables/table1.xml" in types
    doAssert "spreadsheetml.table+xml" in types
  finally:
    z.close()
  removeFile(path)

block: # two tables get distinct parts and ids
  let path = getTempDir() / "xl-tbl-two.xlsx"
  var wb = newWorkbook()
  let ws = wb.active
  ws.append("A", "B")
  ws.append("1", "2")
  ws.addTable("A1:B2", "T1", ["A", "B"])
  ws.addTable("A4:B5", "T2", ["A", "B"])
  wb.save(path)
  wb.close()
  let z = openZip(path)
  try:
    doAssert z.hasEntry("xl/tables/table1.xml")
    doAssert z.hasEntry("xl/tables/table2.xml")
    doAssert "<tableParts count=\"2\"" in z.readEntry("xl/worksheets/sheet1.xml")
  finally:
    z.close()
  removeFile(path)

block: # no style name omits tableStyleInfo
  let path = getTempDir() / "xl-tbl-nostyle.xlsx"
  var wb = newWorkbook()
  let ws = wb.active
  ws.append("X")
  ws.addTable("A1:A1", "T", ["X"], styleName = "")
  wb.save(path)
  wb.close()
  let z = openZip(path)
  try:
    doAssert "<tableStyleInfo" notin z.readEntry("xl/tables/table1.xml")
  finally:
    z.close()
  removeFile(path)

echo "tbooktables: ok"
