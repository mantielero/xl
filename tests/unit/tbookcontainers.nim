## Unit tests for the v2 facade, phase 4 block 7: containers and preserve-only.

import std/[os, strutils]
import ../../src/xlsx/core/value
import ../../src/xlsx/book/bookapi
import ../../src/xlsx/opc
import ../../src/xlsx/zipio

proc partXml(path, name: string): string =
  let z = openZip(path)
  try: z.readEntry(name)
  finally: z.close()

block: # container kinds select the workbook main content type
  let cases = [
    (xckXlsx, "spreadsheetml.sheet.main+xml"),
    (xckXlsm, "macroEnabled.main+xml"),
    (xckXltx, "template.main+xml"),
    (xckXltm, "template.macroEnabled.main+xml"),
  ]
  for (kind, ct) in cases:
    let path = getTempDir() / "xl-container-" & $kind & ".xlsx"
    var wb = newWorkbook(kind = kind)
    wb.active["A1"] = 1
    wb.save(path)
    wb.close()
    doAssert ct in partXml(path, "[Content_Types].xml")
    # The workbook still opens after a round-trip.
    var wb2 = openWorkbook(path)
    doAssert wb2.active["A1"].value.asFloat == 1
    wb2.close()
    removeFile(path)

block: # unknown parts (VBA, pivots, ...) are preserved byte for byte on edit
  let path = getTempDir() / "xl-preserve.xlsm"
  var wb = newWorkbook(kind = xckXlsm)
  wb.active["A1"] = 1
  wb.save(path)
  wb.close()
  # Add an opaque part as if it were a VBA project.
  let pkg = openPackage(path)
  discard pkg.addPart("xl/vbaProject.bin",
    "application/vnd.ms-office.vbaProject", "FAKE-VBA-PROJECT-BYTES")
  pkg.save(path)
  pkg.close()
  # Edit a cell through the facade and save again.
  var wb2 = openWorkbook(path)
  wb2.active["B2"] = 2
  wb2.save()
  wb2.close()
  let z = openZip(path)
  try:
    doAssert z.readEntry("xl/vbaProject.bin") == "FAKE-VBA-PROJECT-BYTES"
  finally:
    z.close()
  removeFile(path)

block: # a wrong password on an unencrypted file is harmless
  let path = getTempDir() / "xl-plain-pw.xlsx"
  var wb = newWorkbook()
  wb.active["A1"] = 7
  wb.save(path)
  wb.close()
  var wb2 = openWorkbook(path, password = "not-used")
  doAssert wb2.active["A1"].value.asFloat == 7
  wb2.close()
  removeFile(path)

echo "tbookcontainers: ok"
