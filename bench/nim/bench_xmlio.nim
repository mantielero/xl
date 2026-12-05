## Benchmark comparing the DOM-free tokenizer with std/parsexml and the
## span-based DOM with std/xmlparser on generated OOXML parts.
##
## Usage: bench_xmlio tokenizer|stdxml FILE
##        bench_xmlio spandom|xmldom FILE
##
## Peak RSS is measured by the Python driver with wait4, so this program only
## reports the number of events and consumes the result.

import std/[cmdline, parsexml, strutils, streams, syncio, times, xmlparser, xmltree]
import ../../src/xlsx/xmlio/spandom

proc benchTokenizer(path: string): int64 =
  var tokenizer = newXmlTokenizer()
  var sourceFile = syncio.open(path, fmRead)
  defer: sourceFile.close()
  var buffer: array[64 * 1024, byte]
  result = 0
  while true:
    let count = sourceFile.readBuffer(addr(buffer[0]), buffer.len)
    if count == 0:
      tokenizer.addChunk([], final = true)
    else:
      tokenizer.addChunk(buffer.toOpenArray(0, count - 1))
    var done = false
    while true:
      let kind = tokenizer.next().kind
      if kind == xtEof:
        done = true
        break
      if kind == xtNeedMore:
        break
      if kind == xtStart:
        inc result
    if done:
      break

proc benchStdXml(path: string): int64 =
  var stream = newFileStream(path, fmRead)
  if stream == nil:
    raise newException(IOError, "cannot open " & path)
  var parser: XmlParser
  parser.open(stream, path)
  defer: parser.close()
  result = 0
  while true:
    parser.next()
    case parser.kind
    of xmlEof:
      break
    of xmlError:
      raise newException(ValueError, "std/parsexml error: " & parser.errorMsg())
    of xmlElementStart, xmlElementOpen:
      inc result
    else:
      discard

proc benchSpandom(path: string): int64 =
  let doc = parseSpandom(readFile(path))
  let saved = doc.serialize()
  if saved.len == 0:
    raise newException(ValueError, "empty serialization")
  for child in doc.root.children:
    if child.localName == "sheet":
      inc result

proc benchXmlDom(path: string): int64 =
  let root = parseXml(readFile(path), {})
  let saved = $root
  if saved.len == 0:
    raise newException(ValueError, "empty serialization")
  for child in root:
    if child.kind == xnElement and child.tag == "sheet":
      inc result

proc main() =
  if paramCount() != 2:
    raise newException(ValueError,
      "usage: bench_xmlio tokenizer|stdxml|spandom|xmldom FILE")
  let mode = paramStr(1)
  let path = paramStr(2)
  let started = cpuTime()
  let events =
    case mode
    of "tokenizer": benchTokenizer(path)
    of "stdxml": benchStdXml(path)
    of "spandom": benchSpandom(path)
    of "xmldom": benchXmlDom(path)
    else: raise newException(ValueError, "unknown mode: " & mode)
  echo "mode=", mode, " events=", events,
    " cpu_seconds=", (cpuTime() - started).formatFloat(ffDecimal, 3)

main()
