## Unit tests for the v2 facade, phase 3c: objects <-> rows and streaming.

import std/[options, os, times]
import ../../src/xlsx/core/value
import ../../src/xlsx/book/bookapi
import ../../src/xlsx/book/objects
import ../../src/xlsx/stream/api

type
  Sale = object
    product: string
    units: int
    price: float
    active: bool
    note: Option[string]

block: # writeObjects writes a header and one row per item
  var wb = newWorkbook()
  let ws = wb.active
  let items = @[
    Sale(product: "Widget", units: 3, price: 1.5, active: true, note: some("x")),
    Sale(product: "Gadget", units: 7, price: 2.0, active: false,
         note: none(string)),
  ]
  ws.writeObjects("B2", items, header = true)
  doAssert ws["B2"].value.asString == "product"
  doAssert ws["C2"].value.asString == "units"
  doAssert ws["B3"].value.asString == "Widget"
  doAssert ws["C3"].value.asFloat == 3
  doAssert ws["D3"].value.asFloat == 1.5
  doAssert ws["E3"].value.asBool == true
  doAssert ws["B4"].value.asString == "Gadget"

block: # readObjects round-trips the typed values, including Option
  var wb = newWorkbook()
  let ws = wb.active
  let items = @[
    Sale(product: "Widget", units: 3, price: 1.5, active: true, note: some("x")),
    Sale(product: "Gadget", units: 7, price: 2.0, active: false,
         note: none(string)),
  ]
  ws.writeObjects("A1", items, header = true)
  let back = readObjects(ws, "A1", Sale, true)
  doAssert back.len == 2
  doAssert back[0].product == "Widget"
  doAssert back[0].units == 3
  doAssert back[0].price == 1.5
  doAssert back[0].active == true
  doAssert back[0].note == some("x")
  doAssert back[1].product == "Gadget"
  doAssert back[1].active == false
  doAssert back[1].note.isNone

block: # writeObjects without header starts data at the cell
  var wb = newWorkbook()
  let ws = wb.active
  ws.writeObjects("A1", @[Sale(product: "Solo", units: 1, price: 9.0,
                               active: true, note: none(string))], header = false)
  doAssert ws["A1"].value.asString == "Solo"
  doAssert ws["B1"].value.asFloat == 1

block: # objects survive a save/open round-trip
  let path = getTempDir() / "xl-objects-rt.xlsx"
  var wb = newWorkbook()
  wb.active.writeObjects("A1", @[
    Sale(product: "RT", units: 5, price: 3.5, active: true, note: some("n"))],
    header = true)
  wb.save(path)
  wb.close()

  var wb2 = openWorkbook(path)
  let back = readObjects(wb2.active, "A1", Sale, true)
  doAssert back.len == 1
  doAssert back[0].product == "RT"
  doAssert back[0].units == 5
  doAssert back[0].note == some("n")
  wb2.close()
  removeFile(path)

block: # streaming writer + reader with the v2 Value
  let path = getTempDir() / "xl-stream-api.xlsx"
  var w = streamWriter(path)
  let s = w.addSheet("Data")
  s.append("Name", "Points")
  s.append("Ada", 42)
  s.append("Grace", 17)
  w.close()

  var count = 0
  for row in streamRows(path):
    inc count
    case count
    of 1:
      doAssert row.cellValue(1).asString == "Name"
    of 2:
      doAssert row.cellValue(1).asString == "Ada"
      doAssert row.cellValue(2).asFloat == 42
    of 3:
      doAssert row.cellValue(1).asString == "Grace"
    else: discard
  doAssert count == 3
  removeFile(path)

echo "tbookobjects: ok"
