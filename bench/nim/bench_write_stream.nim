## Write one configurable dataset with the constant-memory streaming writer.
##
## Usage: bench_write_stream numbers|strings|dates FILE.xlsx [ROWS] [inline|shared]

import std/[cmdline, strutils]
import ../../xl

const Cols = 10

proc main() =
  if paramCount() notIn {2, 3, 4}:
    raise newException(ValueError,
      "usage: bench_write_stream numbers|strings|dates FILE.xlsx [ROWS] [inline|shared]")
  let
    kind = paramStr(1)
    path = paramStr(2)
    rows = if paramCount() >= 3: parseInt(paramStr(3)) else: 1_000_000
    mode = (if paramCount() >= 4 and paramStr(4) == "shared":
              wsmSharedTemp else: wsmInline)

  var writer = openStreamingWriter(path, "Sheet1",
                                   XlWriteOptions(stringMode: mode))
  for row in 0 ..< rows:
    writer.beginRow(row + 1)
    for col in 0 ..< Cols:
      case kind
      of "numbers":
        writer.writeCell(col + 1, numberCell(row * Cols + col))
      of "strings":
        writer.writeCell(col + 1, textCell("value-" & $row & "-" & $col))
      of "dates":
        writer.writeCell(col + 1,
          numberCell(40000.0 + row.float + col.float / Cols.float))
      else:
        raise newException(ValueError, "unknown dataset: " & kind)
    writer.endRow()
  writer.close()

main()
