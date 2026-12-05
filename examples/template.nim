#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

# Template source: https://templates.office.com/en-us/invoice-with-sales-tax-tm03986960

import std/random
import xlsx/book/bookapi

randomize()

# Load an Excel template.
var workbook = openWorkbook("files/template.xltx")
let sheet = workbook.active

# Clear the example values.
for cell in sheet.range("B11:D20"):
  cell[] = ""

# Fill sample data starting below the "B10" item label (column B).
for i in 1 .. rand(5 .. 9):
  sheet[10 + i, 2] = "Item #" & $i
  sheet[10 + i, 4] = rand(50 .. 300)

# Update to formulas.
sheet["D21"].formula = "SUM(D11:D20)"
sheet["D23"].formula = "D21*D22"
sheet["D25"].formula = "D21+D23+D24"

workbook.save("invoice.xlsx")
workbook.close()
