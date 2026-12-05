#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

# Example source: https://xlsxwriter.readthedocs.io/tutorial01.html

import xlsx/book/bookapi

# Some data we want to write to the worksheet.
const expenses = {
  "Rent": 1000,
  "Gas": 100,
  "Food": 300,
  "Gym": 50,
}

# Create a workbook and add a worksheet.
var workbook = newWorkbook("Tutorial1")
let sheet = workbook.active

# Start from the first cell. Rows and columns are 1-based in the v2 API.
var row = 1

# Iterate over the data and write it out row by row.
for (item, cost) in expenses:
  sheet[row, 1] = item
  sheet[row, 2] = cost
  inc row

# Write a total using a formula (leading "=" is optional).
sheet[row, 1] = "Total"
sheet[row, 2].formula = "SUM(B1:B4)"

workbook.save("tutorial1.xlsx")
workbook.close()
