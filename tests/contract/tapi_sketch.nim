## Sketch of the v2 public API (PLAN-V2, section 2).
##
## This file is the compass for phases 1-3: it must compile once the new API
## exists. It is NOT part of `nimble t0/t1` until phase 3. Kept in the tree so the
## target signatures are explicit and reviewable.

import std/times
import ../../src/xl

when defined(xlApiV2Ready):
  # Create and write.
  let wb = newWorkbook()
  let ws = wb.addSheet("Sales")
  ws["A1"] = "Product"
  ws["B1"] = 42
  ws["C1"] = now()
  ws["D1"] = formula"SUM(B1:B10)"
  ws[2, 1] = "Ada"                       # (row, col) 1-based
  ws.append("Grace", 17, 3.5)

  let head = style(bold = true, fill = "#DDDDDD")
  ws.range("A1:D1").style = head
  ws["B2"].style = head + style(numFmt = "0.00")

  ws.range("A1:D1").merge()
  ws.freeze(rows = 1)
  ws.col("A").width = 24
  wb.save("sales.xlsx")

  # Read and edit.
  let wb2 = openWorkbook("in.xlsx")
  let wb3 = openWorkbook("secret.xlsx", password = "hunter2")
  let ws2 = wb2["Data"]
  echo ws2["A1"].str, ws2["B1"].num
  echo ws2["A1"].to(int)
  for row in ws2.rows:
    discard row[1].str
  for c in ws2.range("A1:C10"):
    discard c.value
  ws2["A1"] = "Hello"
  ws2.insertRows(at = 3, count = 2)
  ws2.deleteCols("B:C")
  ws2.range("A1:B2").copyTo("D5")
  ws2.save()

  # Objects <-> rows.
  type Sale = object
    product: string
    units: int
  ws2.writeObjects("A1", @[Sale(product: "x", units: 1)], header = true)
  let rows = ws2.readObjects[Sale]("A1", header = true)

  # Streaming.
  var w = streamWriter("big.xlsx")
  let s = w.addSheet("Data")
  s.append("Name", "Points")
  w.close()
  for row in streamRows("big.xlsx", sheet = "Data"):
    discard row[1].str

echo "tapi_sketch: skipped (v2 API not ready)"
