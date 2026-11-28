## Measure the feasibility of parallel block compression for streamed sheets.
##
## This benchmark does not produce a valid ZIP entry. It compresses equal-size
## blocks with the public whole-buffer `zippy.compress` API and checks each
## block independently. The numbers are an optimistic upper bound: a real
## streaming deflate entry would still need a way to join blocks into one
## DEFLATE stream without buffering the whole worksheet.
##
## Commands:
##   bench_compress_blocks prepare numbers FILE.xml ROWS
##   bench_compress_blocks whole FILE.xml
##   bench_compress_blocks blocks FILE.xml BLOCK_MIB THREADS

import std/[cmdline, monotimes, os, strutils, times]
import zippy

const Cols = 10

proc columnName(column: int): string =
  var value = column
  while value > 0:
    dec value
    result = chr(ord('A') + value mod 26) & result
    value = value div 26

proc usage(): string =
  "usage: bench_compress_blocks prepare numbers|strings FILE.xml ROWS\n" &
  "       bench_compress_blocks whole FILE.xml\n" &
  "       bench_compress_blocks blocks FILE.xml BLOCK_MIB THREADS"

proc prepare(kind, path: string, rows: int) =
  var data = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>" &
    "<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">" &
    "<sheetData>"
  for row in 0 ..< rows:
    data.add "<row r=\"" & $(row + 1) & "\">"
    for col in 0 ..< Cols:
      let reference = columnName(col + 1) & $(row + 1)
      case kind
      of "numbers":
        data.add "<c r=\"" & reference & "\"><v>" & $(row * Cols + col) & "</v></c>"
      of "strings":
        data.add "<c r=\"" & reference & "\" t=\"inlineStr\"><is><t>value-" &
          $row & "-" & $col & "</t></is></c>"
      else:
        raise newException(ValueError, "unknown dataset: " & kind)
    data.add "</row>"
  data.add "</sheetData></worksheet>"
  writeFile(path, data)
  echo "uncompressed_bytes ", data.len

proc readData(path: string): string =
  result = readFile(path)
  if result.len == 0:
    raise newException(ValueError, "empty input file: " & path)

proc compressWhole(path: string) =
  let data = readData(path)
  let started = getMonoTime()
  let payload = compress(cast[pointer](data[0].addr), data.len,
                         DefaultCompression, dfDeflate)
  let elapsed = (getMonoTime() - started).inNanoseconds.float / 1_000_000_000.0
  if uncompress(payload, dfDeflate) != data:
    raise newException(ValueError, "whole-buffer round-trip failed")
  echo "mode whole"
  echo "blocks 1"
  echo "elapsed_s ", elapsed.formatFloat(ffDecimal, 6)
  echo "compressed_bytes ", payload.len

type
  CompressJob = object
    inputs: ptr UncheckedArray[ptr uint8]
    lengths: ptr UncheckedArray[int]
    outputs: ptr UncheckedArray[ptr UncheckedArray[uint8]]
    outputLengths: ptr UncheckedArray[int]
    errors: ptr UncheckedArray[ptr char]
    start, step, count: int

proc compressWorker(job: ptr CompressJob) {.thread.} =
  var index = job.start
  while index < job.count:
    try:
      let payload = compress(job.inputs[index], job.lengths[index],
                             DefaultCompression, dfDeflate)
      copyMem(job.outputs[index][0].addr, payload[0].addr, payload.len)
      job.outputLengths[index] = payload.len
    except CatchableError as exc:
      let message = exc.msg & '\0'
      job.errors[index] = cast[ptr char](allocShared0(message.len))
      copyMem(job.errors[index], message[0].addr, message.len)
    index += job.step

proc compressBlocks(path: string, blockSize, threadCount: int) =
  when not compileOption("threads"):
    raise newException(ValueError, "compile this benchmark with --threads:on")
  else:
    if blockSize <= 0 or threadCount <= 0:
      raise newException(ValueError, "block size and thread count must be positive")
    let data = readData(path)
    let blockCount = (data.len + blockSize - 1) div blockSize
    let inputs = cast[ptr UncheckedArray[ptr uint8]](
      allocShared0(blockCount * sizeof(ptr uint8)))
    let lengths = cast[ptr UncheckedArray[int]](
      allocShared0(blockCount * sizeof(int)))
    let outputs = cast[ptr UncheckedArray[ptr UncheckedArray[uint8]]](
      allocShared0(blockCount * sizeof(ptr UncheckedArray[uint8])))
    let outputLengths = cast[ptr UncheckedArray[int]](
      allocShared0(blockCount * sizeof(int)))
    let errors = cast[ptr UncheckedArray[ptr char]](
      allocShared0(blockCount * sizeof(ptr char)))
    for index in 0 ..< blockCount:
      let offset = index * blockSize
      lengths[index] = min(blockSize, data.len - offset)
      inputs[index] = cast[ptr uint8](data[offset].addr)
      outputs[index] = cast[ptr UncheckedArray[uint8]](
        allocShared0(lengths[index] * 2 + 1024))

    let workers = min(threadCount, blockCount)
    var threads = newSeq[Thread[ptr CompressJob]](workers)
    var jobs = newSeq[ptr CompressJob](workers)
    for workerIndex in 0 ..< workers:
      let job = cast[ptr CompressJob](allocShared0(sizeof(CompressJob)))
      job[] = CompressJob(
        inputs: inputs, lengths: lengths, outputs: outputs,
        outputLengths: outputLengths, errors: errors,
        start: workerIndex, step: workers, count: blockCount)
      jobs[workerIndex] = job

    let started = getMonoTime()
    for workerIndex in 0 ..< workers:
      createThread(threads[workerIndex], compressWorker, jobs[workerIndex])
    joinThreads(threads)
    let elapsed = (getMonoTime() - started).inNanoseconds.float / 1_000_000_000.0

    var total = 0
    for index in 0 ..< blockCount:
      if errors[index] != nil:
        raise newException(ValueError,
          "worker failed: " & $cast[cstring](errors[index]))
      let restored = uncompress(
        cast[pointer](outputs[index][0].addr), outputLengths[index], dfDeflate)
      let offset = index * blockSize
      if restored != data[offset ..< offset + lengths[index]]:
        raise newException(ValueError, "block round-trip failed: " & $index)
      inc total, outputLengths[index]

    for index in 0 ..< blockCount:
      deallocShared(outputs[index])
    deallocShared(inputs)
    deallocShared(lengths)
    deallocShared(outputs)
    deallocShared(outputLengths)
    deallocShared(errors)
    for job in jobs:
      deallocShared(job)

    echo "mode blocks"
    echo "blocks ", blockCount
    echo "threads ", workers
    echo "elapsed_s ", elapsed.formatFloat(ffDecimal, 6)
    echo "compressed_bytes ", total

proc main() =
  if paramCount() < 2:
    raise newException(ValueError, usage())
  case paramStr(1)
  of "prepare":
    if paramCount() != 4:
      raise newException(ValueError, usage())
    prepare(paramStr(2), paramStr(3), parseInt(paramStr(4)))
  of "whole":
    if paramCount() != 2:
      raise newException(ValueError, usage())
    compressWhole(paramStr(2))
  of "blocks":
    if paramCount() != 4:
      raise newException(ValueError, usage())
    compressBlocks(paramStr(2), parseInt(paramStr(3)) * 1024 * 1024,
                   parseInt(paramStr(4)))
  else:
    raise newException(ValueError, usage())

main()
