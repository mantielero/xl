## Unit tests for the v2 ergonomic facade (PLAN-V2, phase 3).

import std/[options, os, times]
import ../../src/xlsx/core/value
import ../../src/xlsx/book/bookapi

block: # create, write by A1, (row, col) 1-based, and ranges
  var wb = newWorkbook()
  let ws = wb.active
  doAssert ws.name == "Sheet1"
  ws["A1"] = "Hello"
  ws["B1"] = 42
  ws["C1"] = 3.5
  ws[2, 1] = "Ada"                 # 1-based: row 2, col 1 -> A2
  doAssert ws["A1"].value.asString == "Hello"
  doAssert ws["B1"].value.asFloat == 42
  doAssert ws["C1"].value.asFloat == 3.5
  doAssert ws[2, 1].value.asString == "Ada"

  ws.range("A3:C3")[] = "x"
  doAssert ws["A3"].value.asString == "x"
  doAssert ws["C3"].value.asString == "x"

block: # booleans and dates
  var wb = newWorkbook()
  let ws = wb.active
  ws["A1"] = true
  doAssert ws["A1"].value.isBoolean
  doAssert ws["A1"].value.asBool
  let stamp = dateTime(2024, mMar, 15, 0, 0, 0, zone = utc())
  ws["A2"] = stamp
  doAssert ws["A2"].value.isDate
  let back = ws["A2"].value.asDateTime
  doAssert back.isSome
  doAssert back.get.utc.year == 2024

block: # round-trip through a saved file
  let path = getTempDir() / "xl-bookapi-rt.xlsx"
  var wb = newWorkbook()
  let ws = wb.active
  ws["A1"] = "Name"
  ws["B1"] = 7
  ws["A2"] = "x"
  wb.save(path)
  wb.close()

  var wb2 = openWorkbook(path)
  let ws2 = wb2["Sheet1"]
  doAssert ws2["A1"].value.asString == "Name"
  doAssert ws2["B1"].value.asFloat == 7
  doAssert ws2[1, 1].value.asString == "Name"
  wb2.close()
  removeFile(path)

block: # editing an opened workbook and saving in place
  let path = getTempDir() / "xl-bookapi-edit.xlsx"
  var wb = newWorkbook()
  wb.active["A1"] = 1
  wb.save(path)
  wb.close()

  var wb2 = openWorkbook(path)
  wb2.active["A1"] = 99
  wb2.save()                # in place
  wb2.close()

  var wb3 = openWorkbook(path)
  doAssert wb3.active["A1"].value.asFloat == 99
  wb3.close()
  removeFile(path)

block: # range iteration yields 1-based cells
  var wb = newWorkbook()
  let ws = wb.active
  var refs: seq[string]
  for c in ws.range("A1:B2"):
    refs.add c.refText
  doAssert refs == @["A1", "B1", "A2", "B2"]

block: # Value conversions
  doAssert numberValue(3.5).asFloat == 3.5
  doAssert textValue("hi").asString == "hi"
  doAssert boolValue(false).asBool == false
  doAssert numberValue(2).asInt == 2
  doAssert emptyValue().isEmpty

echo "tbookapi: ok"
