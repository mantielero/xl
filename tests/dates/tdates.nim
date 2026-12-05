import std/[options, times]
import ../../src/xlsx/book/bookapi

let wb = openWorkbook("tests/dates/dates.xlsx")
let ws = wb.active

# Date cells are recognised by their number format.
doAssert ws["A1"].value.asDateTime.get ==
  dateTime(2022, Month.mFeb, 12, 0, 0, 0, 0, utc())
doAssert ws["A2"].value.asDateTime.get ==
  dateTime(1945, Month.mDec, 25, 0, 0, 0, 0, utc())
doAssert ws["A3"].value.asDateTime.get ==
  dateTime(1995, Month.mApr, 1, 0, 0, 0, 0, utc())
doAssert ws["A4"].value.asDateTime.get ==
  dateTime(1900, Month.mJan, 11, 0, 0, 0, 0, utc())
doAssert ws["A5"].value.asDateTime.get ==
  dateTime(1900, Month.mMar, 3, 0, 0, 0, 0, utc())

# Datetime cells keep their time component.
let dt = ws["A7"].value.asDateTime.get
doAssert dt == dateTime(1900, Month.mMar, 3, 13, 0, 0, 0, utc())
wb.close()

echo "tdates: ok"
