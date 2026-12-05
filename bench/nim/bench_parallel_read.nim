## Benchmark for Phase 2, task 2.7: sequential versus parallel per-sheet
## streaming reads.
##
## Build and run:
##   nim c -d:release --mm:orc --threads:on \
##     -o:/tmp/opencode/bench_parallel_read bench/nim/bench_parallel_read.nim
##   /tmp/opencode/bench_parallel_read sequential bench/data/multisheet_4x50k.xlsx
##   /tmp/opencode/bench_parallel_read parallel bench/data/multisheet_4x50k.xlsx 4

import std/[cmdline, monotimes, strutils, times]
import ../../src/xlsx/reader

const
  Repeats = 3
  FnvOffset = 14695981039346656037'u64
  FnvPrime = 1099511628211'u64

type Stats = object
  rows, cells, nonEmpty, textLength: int
  checksum: uint64

proc sheetCount(path: string): int =
  let reader = openReader(path)
  defer: reader.close()
  result = reader.count

proc noteValue(stats: var Stats, value: string) {.inline.} =
  inc stats.nonEmpty
  inc stats.textLength, value.len
  for ch in value:
    stats.checksum = stats.checksum * FnvPrime xor uint64(ord(ch))

proc collectSequential(path: string): seq[Stats] =
  let reader = openReader(path)
  defer: reader.close()
  for sheet in reader.sheets:
    var item = Stats(checksum: FnvOffset)
    for row in sheet.rows:
      inc item.rows
      for cell in row.cells:
        inc item.cells
        if not cell.isEmpty:
          noteValue(item, cell.value)
    result.add item

proc collectParallel(path: string, threads: int): seq[Stats] =
  let count = sheetCount(path)
  let slots = cast[ptr UncheckedArray[Stats]](
    allocShared0(count * sizeof(Stats)))
  try:
    for index in 0 ..< count:
      slots[index].checksum = FnvOffset

    proc collect(sheetIndex: int, row: XlStreamRow,
                 context: pointer) {.gcsafe, nimcall.} =
      let items = cast[ptr UncheckedArray[Stats]](context)
      inc items[sheetIndex].rows
      for cell in row.cells:
        inc items[sheetIndex].cells
        if not cell.isEmpty:
          noteValue(items[sheetIndex], cell.value)

    readSheetsParallel(path, collect, cast[pointer](slots),
                       defaultReaderOptions(), threads)
    result = newSeq[Stats](count)
    for index in 0 ..< count:
      result[index] = slots[index]
  finally:
    deallocShared(slots)

proc aggregate(items: seq[Stats]): Stats =
  result.checksum = FnvOffset
  for item in items:
    result.rows += item.rows
    result.cells += item.cells
    result.nonEmpty += item.nonEmpty
    result.textLength += item.textLength
    result.checksum = result.checksum + item.checksum

proc elapsedSeconds(start: MonoTime): float =
  (getMonoTime() - start).inNanoseconds.float / 1e9

proc main() =
  if paramCount() < 2:
    raise newException(ValueError,
      "usage: bench_parallel_read sequential|parallel FILE [THREADS]")
  let mode = paramStr(1)
  if mode notin ["sequential", "parallel"]:
    raise newException(ValueError, "unknown mode: " & mode)
  let path = paramStr(2)
  let threads = if mode == "parallel" and paramCount() >= 3:
    parseInt(paramStr(3))
  else:
    1

  var best = Inf
  var summary = Stats()
  for _ in 0 ..< Repeats:
    let started = getMonoTime()
    let items = if mode == "sequential":
      collectSequential(path)
    else:
      collectParallel(path, threads)
    let seconds = elapsedSeconds(started)
    if seconds < best:
      best = seconds
      summary = aggregate(items)

  echo "mode=", mode, " threads=", threads, " repeats=", Repeats,
    " seconds=", best.formatFloat(ffDecimal, 4)
  echo "rows=", summary.rows, " cells=", summary.cells,
    " non_empty=", summary.nonEmpty, " text_length=", summary.textLength,
    " checksum=", summary.checksum.toHex

main()
