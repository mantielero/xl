#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

# Example source: https://www.gemboxsoftware.com/spreadsheet/examples/c-sharp-vb-net-excel-style-formatting/202

import xlsx/book/bookapi
import xlsx/core/style

var workbook = newWorkbook("Styles")
let sheet = workbook.active

sheet.col(1).width = 30
sheet.col(2).width = 35

# Header row.
sheet["A1"] = "Style"
sheet["B1"] = "Result"
let headerStyle = Style(raw: XlStyle(
  font: XlFont(size: some(15.0), bold: some(true),
               color: some(XlColor(rgb: some("44546A")))),
  border: XlBorder(bottom: some(XlSide(style: some("thick"),
                                       color: some(XlColor(rgb: some("4472C4"))))))))
sheet["A1"].style = headerStyle
sheet["B1"].style = headerStyle

proc setRow(row: int, label: string) =
  sheet[row, 1] = label

var row = 2

let side = XlSide(style: some("thin"), color: some(XlColor(rgb: some("FC0101"))))
setRow(row, "border")
sheet[row, 2].style = Style(raw: XlStyle(border: XlBorder(
  left: some(side), right: some(side), top: some(side), bottom: some(side),
  diagonal: some(side), diagonalUp: some(true), diagonalDown: some(true))))

row += 2
setRow(row, "fill.patternFill")
sheet[row, 2].style = Style(raw: XlStyle(fill: XlFill(patternFill: some(
  XlPattern(patternType: some("lightGrid"),
            fgColor: some(XlColor(rgb: some("FF00B050"))),
            bgColor: some(XlColor(rgb: some("FFFFFF00"))))))))

row += 2
setRow(row, "font.color")
sheet[row, 2] = "XlColor(rgb: 0070C0)"
sheet[row, 2].style = Style(raw: XlStyle(font: XlFont(
  color: some(XlColor(rgb: some("0070C0"))))))

row += 2
setRow(row, "font.italic")
sheet[row, 2] = "true"
sheet[row, 2].style = style(italic = true)

row += 2
setRow(row, "font.name")
sheet[row, 2] = "Comic Sans MS"
sheet[row, 2].style = Style(raw: XlStyle(font: XlFont(name: some("Comic Sans MS"))))

row += 2
setRow(row, "font.vertAlign")
sheet[row, 2] = "superscript"
sheet[row, 2].style = Style(raw: XlStyle(font: XlFont(
  vertAlign: some("superscript"))))

row += 2
setRow(row, "font.size")
sheet[row, 2] = "18.0"
sheet[row, 2].style = style(size = 18.0)

row += 2
setRow(row, "font.strike")
sheet[row, 2] = "true"
sheet[row, 2].style = Style(raw: XlStyle(font: XlFont(strike: some(true))))

row += 2
setRow(row, "font.underline")
sheet[row, 2] = "double"
sheet[row, 2].style = Style(raw: XlStyle(font: XlFont(underline: some("double"))))

row += 2
setRow(row, "font.bold")
sheet[row, 2] = "true"
sheet[row, 2].style = style(bold = true)

row += 2
setRow(row, "alignment.horizontal")
sheet[row, 2] = "center"
sheet[row, 2].style = Style(raw: XlStyle(alignment: XlAlignment(
  horizontal: some("center"))))

row += 2
setRow(row, "alignment.indent")
sheet[row, 2] = "five"
sheet[row, 2].style = Style(raw: XlStyle(alignment: XlAlignment(indent: some(5))))

row += 2
setRow(row, "alignment.verticalText")
sheet[row, 2] = "true"
sheet[row, 2].style = Style(raw: XlStyle(alignment: XlAlignment(
  verticalText: some(true))))

row += 2
setRow(row, "numFmt.code")
sheet[row, 2] = 1234
sheet[row, 2].style = style(numFmt = "#.##0,00 [$Krakozhian Money Units]")

row += 2
setRow(row, "alignment.textRotation")
sheet[row, 2] = "35 degrees up"
sheet[row, 2].style = Style(raw: XlStyle(alignment: XlAlignment(
  textRotation: some(35))))

row += 2
setRow(row, "alignment.shrinkToFit")
sheet[row, 2] = "This property is set to true so this text appears shrunk."
sheet[row, 2].style = Style(raw: XlStyle(alignment: XlAlignment(
  shrinkToFit: some(true))))

row += 2
setRow(row, "alignment.vertical")
sheet[row, 2] = "top"
sheet[row, 2].style = Style(raw: XlStyle(alignment: XlAlignment(
  vertical: some("top"))))
sheet.row(row).height = 35.0

row += 2
setRow(row, "alignment.wrapText")
sheet[row, 2] = "This property is set to true so this text appears broken into " &
  "multiple lines."
sheet[row, 2].style = Style(raw: XlStyle(alignment: XlAlignment(
  wrapText: some(true))))

workbook.save("styles.xlsx")
workbook.close()
