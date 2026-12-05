## Microbenchmark comparing std/strutils.parseFloat with the Eisel-Lemire
## parser used by the streaming reader.
##
## Build and run:
##   nim c -d:release --mm:orc -o:/tmp/opencode/bench_number_parse \
##     bench/nim/bench_number_parse.nim
##   /tmp/opencode/bench_number_parse spreadsheet
##   /tmp/opencode/bench_number_parse scientific

import std/[cmdline, random, strutils, times]
import ../../src/xlsx/private/fastfloat

const
  Count = 1_000_000
  Repeats = 3

type Dataset = enum
  dsSpreadsheet
  dsScientific

proc makeSpreadsheet(rng: var Rand): string =
  let
    whole = rng.rand(1_000_000_000)
    cents = rng.rand(99)
    negative = rng.rand(4) == 0
  result = newStringOfCap(20)
  if negative:
    result.add '-'
  result.add $whole
  result.add '.'
  if cents < 10:
    result.add '0'
  result.add $cents

proc makeScientific(rng: var Rand): string =
  let
    digitCount = rng.rand(18) + 1
    exponent = rng.rand(670) - 350
    negative = rng.rand(1) == 1
    dotAt = rng.rand(digitCount + 1)
  result = newStringOfCap(32)
  if negative:
    result.add '-'
  for j in 0 ..< digitCount:
    if j == dotAt:
      result.add '.'
    let first = if j == 0: rng.rand(8) + 1 else: rng.rand(9)
    result.add char(ord('0') + first)
  if dotAt == digitCount:
    result.add '.'
  result.add 'e'
  result.add $exponent

proc run(dataset: Dataset) =
  var rng = initRand(20261128)
  var values: seq[string]
  values.newSeq(Count)
  for i in 0 ..< Count:
    values[i] = case dataset
    of dsSpreadsheet: makeSpreadsheet(rng)
    of dsScientific: makeScientific(rng)

  var stdSeconds = Inf
  var stdChecksum = 0'u64
  for _ in 0 ..< Repeats:
    var checksum = 0'u64
    let started = cpuTime()
    for text in values:
      checksum += cast[uint64](parseFloat(text))
    let elapsed = cpuTime() - started
    if elapsed < stdSeconds:
      stdSeconds = elapsed
    stdChecksum = checksum

  var fastSeconds = Inf
  var fastChecksum = 0'u64
  for _ in 0 ..< Repeats:
    var checksum = 0'u64
    let started = cpuTime()
    for text in values:
      checksum += cast[uint64](parseFloatFast(text))
    let elapsed = cpuTime() - started
    if elapsed < fastSeconds:
      fastSeconds = elapsed
    fastChecksum = checksum

  doAssert stdChecksum == fastChecksum, "checksum mismatch: " &
    $stdChecksum & " vs " & $fastChecksum
  echo "dataset=", $dataset, " count=", Count, " repeats=", Repeats
  echo "parseFloat      seconds=", stdSeconds.formatFloat(ffDecimal, 4),
    " checksum=", stdChecksum.toHex
  echo "parseFloatFast  seconds=", fastSeconds.formatFloat(ffDecimal, 4),
    " checksum=", fastChecksum.toHex
  echo "speedup=", (stdSeconds / fastSeconds).formatFloat(ffDecimal, 2), "x"

proc main() =
  if paramCount() != 1:
    raise newException(ValueError,
      "usage: bench_number_parse spreadsheet|scientific")
  case paramStr(1)
  of "spreadsheet": run(dsSpreadsheet)
  of "scientific": run(dsScientific)
  else:
    raise newException(ValueError, "unknown dataset: " & paramStr(1))

main()
