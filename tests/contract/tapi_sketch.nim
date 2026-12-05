## Contract test for the v2 public API (PLAN-V2, section 2 / phase 3).
##
## Compiles and exercises the subset implemented so far: create, open, read and
## write cells by A1 and 1-based (row, col), ranges and save. The full surface
## (append, style(), merge, freeze, objects, streaming) is guarded by
## `defined(xlApiV2Full)` and arrives in later increments.

import std/[options, os]
import ../../src/xlsx/core/value
import ../../src/xlsx/book/bookapi
import ../../src/xlsx/book/objects
import ../../src/xlsx/stream/api

proc absolutePath(name: string): string =
  getTempDir() / ("xl-api-sketch-" & name)

# Create and write.
let wb = newWorkbook()
let ws = wb.active
ws["A1"] = "Product"
ws["B1"] = 42
ws[2, 1] = "Ada"                    # 1-based (row, col)
doAssert ws["A1"].value.asString == "Product"
doAssert ws["B1"].value.asInt == 42
doAssert ws[2, 1].value.asString == "Ada"

# Ranges.
ws.range("A3:D3")[] = 0
doAssert ws["C3"].value.asFloat == 0

# Save and read back.
let path = absolutePath("rt.xlsx")
wb.save(path)
wb.close()

let wb2 = openWorkbook(path)
let ws2 = wb2["Sheet1"]
doAssert ws2["A1"].value.asString == "Product"
doAssert ws2["B1"].value.asInt == 42
doAssert ws2["D3"].value.asFloat == 0
wb2.close()
removeFile(path)

# append / merge / freeze / column width (phase 3b).
let wb3 = newWorkbook()
let ws3 = wb3.active
ws3.append("Name", "Score")
ws3.append("Ada", 42)
ws3.range("A4:C4").merge()
ws3.freeze(rows = 1)
ws3.col("A").width = 24
let p3 = absolutePath("3b.xlsx")
wb3.save(p3)
wb3.close()
removeFile(p3)

# Objects <-> rows (phase 3c).
type Row = object
  name: string
  score: int
let wb4 = newWorkbook()
let ws4 = wb4.active
ws4.writeObjects("A1", @[Row(name: "Ada", score: 42)], header = true)
let back = readObjects(ws4, "A1", Row, true)
doAssert back.len == 1 and back[0].name == "Ada" and back[0].score == 42

# Streaming (phase 3c).
let sp = absolutePath("stream.xlsx")
var w = streamWriter(sp)
w.addSheet("Data").append("Name", "Points")
w.close()
for r in streamRows(sp):
  doAssert r.cellValue(1).asString == "Name"
removeFile(sp)

# Styles (phase 4 block 1, create mode).
let wbs = newWorkbook()
let wss = wbs.active
wss.append("Name", "Score")
let head = style(bold = true, fill = "#DDDDDD")
wss.range("A1:B1").style = head
wss["B2"].style = head + style(numFmt = "0.00")
let ps = absolutePath("styles.xlsx")
wbs.save(ps)
wbs.close()
removeFile(ps)

# Formulas (phase 4 block 2).
let wbf = newWorkbook()
let wsf = wbf.active
wsf["A1"] = 1
wsf["A2"] = 2
wsf["A3"].formula = "SUM(A1:A2)"
wsf["B1"].arrayFormula("SUM(A1:A2)", "B1:B2")
doAssert wsf["A3"].formula == "SUM(A1:A2)"
let pf = absolutePath("formulas.xlsx")
wbf.save(pf)
wbf.close()
removeFile(pf)

# Sheet structure (phase 4 block 3).
let wbt = newWorkbook()
let wst = wbt.active
wst.append("a", "b")
wst.row(1).height = 20.0
wst.col("A").width = 24
let pt = absolutePath("structure.xlsx")
wbt.save(pt)
wbt.close()
removeFile(pt)

# Structural edits (phase 4 block 4).
let wbe = newWorkbook()
let wse = wbe.active
wse["A1"] = 1
wse["A2"] = 2
wse["A3"].formula = "SUM(A1:A2)"
wse.insertRows(1, 1)
wse.deleteCols(4, 1)
doAssert wse["A4"].formula == "SUM(A2:A3)"

# Validation and conditional formatting (phase 4 block 5).
let wbv = newWorkbook()
let wsv = wbv.active
wsv["A1"] = "x"
wsv.addValidation listValidation("B1:B5", ["Yes", "No"])
wsv.conditionalFormat("A1:A5", [dataBarRule("FF638EC6")])
let pv = absolutePath("validation.xlsx")
wbv.save(pv)
wbv.close()
removeFile(pv)

# Tables, comments and images (phase 4 block 5b).
let wbx = newWorkbook()
let wsx = wbx.active
wsx.append("A", "B")
wsx.append("1", "2")
wsx.addTable("A1:B2", "T", ["A", "B"])
wsx["A1"].addComment("note")
let px = absolutePath("features.xlsx")
wbx.save(px)
wbx.close()
removeFile(px)

# Document properties and protection (phase 4 block 6).
let wbd = newWorkbook()
wbd.active["A1"] = 1
wbd.setTitle("Report")
wbd.active.protectSheet("pw")
wbd.protectWorkbook("pw2")
let pd = absolutePath("docprops.xlsx")
wbd.save(pd)
wbd.close()
removeFile(pd)

# Containers (phase 4 block 7).
let wbc = newWorkbook(kind = xckXlsm)
wbc.active["A1"] = 1
let pc = absolutePath("macro.xlsm")
wbc.save(pc)
wbc.close()
removeFile(pc)

when defined(xlApiV2Full):
  discard
    # Full surface.

echo "tapi_sketch: ok"
