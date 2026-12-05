#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

# Example source: https://xlsxwriter.readthedocs.io/example_merge_rich.html
#
# Simplification: the v2 facade writes plain cell text, so this shows a merged,
# centred cell rather than per-run rich text.

import xlsx/book/bookapi
import xlsx/core/style

var workbook = newWorkbook("Merge Rich String")
let sheet = workbook.active

sheet.range("B2:E5").merge()
sheet["B2"] = "This is red and this is blue"
sheet["B2"].style = Style(raw: XlStyle(alignment: XlAlignment(
  horizontal: some("center"), vertical: some("center"))))

workbook.save("merge_rich_string.xlsx")
workbook.close()
