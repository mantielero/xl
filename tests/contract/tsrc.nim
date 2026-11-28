## Verify that the public entry point under `src/` exports the frozen API.

import std/[os, options]
import ../../src/xl

proc main() =
  let path = getTempDir() / "xl-src-entry.xlsx"
  var workbook = newWorkbook()
  var sheet = workbook.add("Src")
  sheet.cell("A1").value = "ok"
  sheet["B1"].number = 42.0
  sheet["B1"].font = XlFont(bold: true)
  workbook.save(path)

  let loaded = xl.load(path)
  var names: seq[string] = @[]
  for name in loaded.sheetNames:
    names.add name
  doAssert names == @["Src"]
  let loadedSheet = loaded.sheet("Src")
  doAssert loadedSheet.cell("A1").value == "ok"
  doAssert loadedSheet.cell("B1").number == 42.0
  doAssert loadedSheet.cell("B1").font.bold.get(false)

main()
echo "tsrc: src entry point exports the public API"
