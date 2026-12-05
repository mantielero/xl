## Compare the previous writer number formatting with the exact formatters.
##
## Usage: bench_number_format [SAMPLES]
## Prints the best `cpuTime` of three loops and a checksum that keeps the
## compiler from removing the conversion work.

import std/[cmdline, strutils, times]
import ../../src/xlsx/writer/numbers

proc main() =
  let samples = if paramCount() > 0: parseInt(paramStr(1)) else: 1_000_000
  var floating = newSeq[float64](samples)
  var integers = newSeq[int64](samples)
  for i in 0 ..< samples:
    floating[i] = 0.1 * float64(i) + float64(i mod 100) / 100.0
    integers[i] = int64(i) * 1000'i64 + int64(i mod 97)

  var
    bestLegacyFloat = Inf
    bestNewFloat = Inf
    bestLegacyInt = Inf
    bestNewInt = Inf
    checksumLegacyFloat = 0
    checksumNewFloat = 0
    checksumLegacyInt = 0
    checksumNewInt = 0

  for _ in 0 ..< 3:
    var started = cpuTime()
    var sink = 0
    for value in floating:
      let text = $value
      sink += text.len
      if text.len > 0:
        sink += ord(text[0])
    let legacyFloat = cpuTime() - started
    if legacyFloat < bestLegacyFloat:
      bestLegacyFloat = legacyFloat
      checksumLegacyFloat = sink

    started = cpuTime()
    sink = 0
    var buffer = newStringOfCap(32)
    for value in floating:
      buffer.setLen(0)
      appendNumber(buffer, value)
      sink += buffer.len
      if buffer.len > 0:
        sink += ord(buffer[0])
    let newFloat = cpuTime() - started
    if newFloat < bestNewFloat:
      bestNewFloat = newFloat
      checksumNewFloat = sink

    started = cpuTime()
    sink = 0
    for value in integers:
      let text = $float64(value)
      sink += text.len
      if text.len > 0:
        sink += ord(text[0])
    let legacyInt = cpuTime() - started
    if legacyInt < bestLegacyInt:
      bestLegacyInt = legacyInt
      checksumLegacyInt = sink

    started = cpuTime()
    sink = 0
    buffer.setLen(0)
    for value in integers:
      buffer.setLen(0)
      appendInteger(buffer, value)
      sink += buffer.len
      if buffer.len > 0:
        sink += ord(buffer[0])
    let newInt = cpuTime() - started
    if newInt < bestNewInt:
      bestNewInt = newInt
      checksumNewInt = sink

  echo "samples: ", samples
  echo "float, legacy $: ", bestLegacyFloat, " s, checksum=", checksumLegacyFloat
  echo "float, appendNumber: ", bestNewFloat, " s, checksum=", checksumNewFloat,
       ", speedup=", bestLegacyFloat / bestNewFloat, "x"
  echo "integer, legacy float conversion: ", bestLegacyInt, " s, checksum=",
       checksumLegacyInt
  echo "integer, appendInteger: ", bestNewInt, " s, checksum=", checksumNewInt,
       ", speedup=", bestLegacyInt / bestNewInt, "x"

main()
