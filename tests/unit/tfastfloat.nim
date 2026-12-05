## Equivalence and edge-case tests for the internal fast float parser.

import std/[math, random]
import ../../src/xlsx/private/fastfloat

proc cStrtod(text: cstring, endptr: ptr cstring): cdouble {.
  importc: "strtod", header: "<stdlib.h>".}

proc referenceParse(text: string): float64 =
  var endptr: cstring = nil
  result = cStrtod(text.cstring, addr endptr)
  doAssert endptr != nil

proc bits(value: float64): uint64 = cast[uint64](value)

proc assertSame(text: string) =
  let expected = referenceParse(text)
  var actual: float64
  doAssert tryParseFloat(text, actual), "parser rejected " & text
  if classify(expected) == fcNan or classify(actual) == fcNan:
    doAssert classify(expected) == classify(actual), "NaN mismatch for " & text
  else:
    doAssert bits(actual) == bits(expected),
      "mismatch for " & text & ": got " & $bits(actual) & ", expected " & $bits(expected)

proc assertEdgeCases() =
  for text in [
      "0", "-0", "+0", "0.0", "-0.0", "1", "-1", "123.45", "0.125",
      "000123.45600", "1e0", "1E+0", "1e-0", "1.23e5", "-1.23e-5",
      "9007199254740991", "9007199254740992", "9007199254740993",
      "18446744073709551615", "1234567890123456789", "0.1", "0.3",
      "2.2250738585072014e-308", "2.2250738585072011e-308",
      "1.7976931348623157e308", "1.7976931348623159e308",
      "4.9406564584124654e-324", "2.4703282292062327e-324",
      "2.4703282292062328e-324", "1e-323", "1e-324", "1e-325",
      "1e308", "1e309", "-1e309", "1e-400", "0e999", "-0e-999",
      "100000000000000000000000000000000000000000000000000",
      "1234567890123456789000000000000",
      "123456789012345678901234567890",
      "18446744073709551616", "900719925474099312345678901",
      "0.1234567890123456789012345", "9999999999999999999999999999e-5",
      "0.000000000000000000000000000000000000000000000001",
      "2.2250738585072011360574097967091319759348195463516456480234261097e-308",
      "123456789012345678901234567890123456789012345678901234567890e-50"
    ]:
    assertSame(text)
  doAssert parseFloatFast("3.14") == 3.14
  doAssert bits(parseFloatFast("-0")) == bits(-0.0)
  doAssert parseFloatFast("inf") == Inf
  doAssert parseFloatFast("nan").isNaN
  for text in ["", "-", "+", "1e", "1e+", "1.2.3", "abc", " 1", "1 "]:
    var value: float64
    doAssert not tryParseFloat(text, value), "accepted invalid input: " & text
    try:
      discard parseFloatFast(text)
      doAssert false, "accepted invalid input: " & text
    except ValueError:
      discard
  echo "tfastfloat: edge cases and stdlib-compatible invalid input handling work"

proc assertRandomEquivalence() =
  const sampleCount = 1_000_000
  var rng = initRand(20261128)
  var mismatches = 0
  for _ in 0 ..< sampleCount:
    let
      digitCount = rng.rand(18) + 1
      exponent = rng.rand(670) - 350
      negative = rng.rand(1) == 1
      dotAt = rng.rand(digitCount + 1)
    var text = newStringOfCap(32)
    if negative:
      text.add '-'
    for j in 0 ..< digitCount:
      if j == dotAt:
        text.add '.'
      let first = if j == 0: rng.rand(8) + 1 else: rng.rand(9)
      text.add char(ord('0') + first)
    if dotAt == digitCount:
      text.add '.'
    text.add 'e'
    text.add $exponent
    let expected = referenceParse(text)
    var actual: float64
    if not tryParseFloat(text, actual) or bits(actual) != bits(expected):
      inc mismatches
      if mismatches <= 5:
        echo "mismatch: ", text, " got=", $bits(actual), " expected=", $bits(expected)
  doAssert mismatches == 0, $mismatches & " mismatches"
  echo "tfastfloat: ", sampleCount, " random decimals match strtod bit for bit"

assertEdgeCases()
assertRandomEquivalence()
