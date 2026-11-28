#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Parallel per-sheet streaming reads.
##
## `readSheetsParallel` distributes whole worksheets among workers. Every worker
## opens its own `XlReader`, so no reader, tokenizer or shared-string cache is
## shared between threads. The callback must be `gcsafe`; if it accumulates
## results, it should write to a distinct slot per sheet or synchronize access
## itself. `summarizeSheetsParallel` provides a ready-made, allocation-free
## accumulator that follows that pattern.
##
## Parallel callbacks receive rows only, so these helpers disable the initial
## worksheet metadata pass in their readers. Compile with `--threads:on` to use
## real workers. Without thread support the same API processes the sheets
## sequentially, which keeps the library usable in single-threaded builds.

import stream

when compileOption("threads"):
  import std/[osproc, strutils, typedthreads]

type
  XlParallelError* = object of CatchableError
    ## Raised when a worker fails while reading sheets in parallel.

  XlSheetSummary* = object
    ## Bounded summary of one worksheet.
    sheetIndex*: int
      ## Zero-based position in workbook order.
    name*: string
      ## Worksheet name.
    rows*: int
      ## Number of streamed rows, including gaps.
    cells*: int
      ## Number of streamed cells, including empty placeholders.
    nonEmpty*: int
      ## Number of cells with a value.
    textLength*: int
      ## Total length of decoded cell values.
    checksum*: uint64
      ## FNV-1a checksum of decoded cell values.

proc rowOnlyOptions(options: XlReaderOptions): XlReaderOptions {.inline.} =
  ## Parallel callbacks receive rows only, so the initial metadata pass is
  ## redundant in every worker.
  result = options
  result.readSheetMetadata = false

proc defaultSummary(): XlSheetSummary {.inline.} =
  XlSheetSummary(checksum: 14695981039346656037'u64)

proc noteValue(item: var XlSheetSummary, value: string) {.inline.} =
  inc item.nonEmpty
  inc item.textLength, value.len
  for ch in value:
    item.checksum = item.checksum * 1099511628211'u64 xor uint64(ord(ch))

proc resolveThreadCount(requested, sheetCount: int): int =
  ## Return a worker count in `1 .. sheetCount`; `requested <= 0` means auto.
  if sheetCount <= 0:
    return 0
  when compileOption("threads"):
    result = if requested <= 0: countProcessors() else: requested
  else:
    result = 1
  if result < 1:
    result = 1
  if result > sheetCount:
    result = sheetCount

proc summarySheetCount(path: string, options: XlReaderOptions): int =
  let reader = openReader(path, options)
  defer: reader.close()
  result = reader.count

when compileOption("threads"):
  type
    ParallelJob = object
      path: string
      options: XlReaderOptions
      workerIndex: int
      first: int
      step: int
      sheetCount: int
      onRow: proc(sheetIndex: int, row: XlStreamRow) {.gcsafe.}
      errors: ptr UncheckedArray[ptr char]

  proc storeFailure(slot: ptr ptr char, message: string) =
    ## Copy a worker message into shared, caller-owned memory. GC references
    ## must not cross the join boundary.
    if message.len == 0 or slot[] != nil:
      return
    let buffer = cast[ptr UncheckedArray[char]](allocShared(message.len + 1))
    copyMem(buffer, addr message[0], message.len)
    buffer[message.len] = '\0'
    slot[] = cast[ptr char](buffer)

  proc parallelWorker(jobPtr: ptr ParallelJob) {.thread.} =
    let job = jobPtr[]
    var failure = ""
    var sheetIndex = job.first
    try:
      let reader = openReader(job.path, job.options)
      defer: reader.close()
      while sheetIndex < job.sheetCount:
        let sheet = reader.sheet(sheetIndex)
        for row in sheet.rows:
          job.onRow(sheetIndex, row)
        inc sheetIndex, job.step
    except CatchableError as exc:
      failure = "sheet " & $sheetIndex & ": " & exc.msg
    storeFailure(addr job.errors[job.workerIndex], failure)

proc readSheetsParallel*(path: string,
                         onRow: proc(sheetIndex: int, row: XlStreamRow) {.gcsafe.},
                         options = defaultReaderOptions(), threadCount = 0) =
  ## Stream every worksheet, distributing whole sheets among `threadCount`
  ## workers. A non-positive `threadCount` uses the number of processors.
  ##
  ## Each worker owns its `XlReader`. `onRow` must not mutate state shared with
  ## other workers without synchronization; `summarizeSheetsParallel` shows the
  ## safe pattern of one result slot per sheet. Worker failures are joined
  ## before `XlParallelError` is raised in the caller's thread.
  let rowOptions = rowOnlyOptions(options)
  let sheetCount = summarySheetCount(path, rowOptions)
  let workers = resolveThreadCount(threadCount, sheetCount)
  if workers == 0:
    return

  when compileOption("threads"):
    let errorSlots = cast[ptr UncheckedArray[ptr char]](
      allocShared0(workers * sizeof(ptr char)))
    var threads = newSeq[Thread[ptr ParallelJob]](workers)
    var jobs = newSeq[ptr ParallelJob](workers)
    for workerIndex in 0 ..< workers:
      let jobPtr = cast[ptr ParallelJob](alloc0(sizeof(ParallelJob)))
      jobPtr[] = ParallelJob(
        path: path,
        options: rowOptions,
        workerIndex: workerIndex,
        first: workerIndex,
        step: workers,
        sheetCount: sheetCount,
        onRow: onRow,
        errors: errorSlots
      )
      jobs[workerIndex] = jobPtr
      createThread(threads[workerIndex], parallelWorker, jobPtr)
    joinThreads(threads)
    for jobPtr in jobs:
      `=destroy`(jobPtr[])
      dealloc(jobPtr)

    var failures: seq[string]
    for index in 0 ..< workers:
      let slot = errorSlots[index]
      if slot != nil:
        failures.add $cast[cstring](slot)
        deallocShared(slot)
    deallocShared(errorSlots)
    if failures.len > 0:
      raise newException(XlParallelError,
        "parallel sheet read failed: " & failures.join("; "))
  else:
    try:
      let reader = openReader(path, rowOptions)
      defer: reader.close()
      for sheet in reader.sheets:
        for row in sheet.rows:
          onRow(sheet.index, row)
    except CatchableError as exc:
      raise newException(XlParallelError,
        "parallel sheet read failed: " & exc.msg)

proc summarizeSheetsParallel*(path: string,
                              options = defaultReaderOptions(),
                              threadCount = 0): seq[XlSheetSummary] =
  ## Return one bounded `XlSheetSummary` per worksheet, read in parallel.
  ##
  ## The summaries are returned in workbook order. Each worker updates only the
  ## slots assigned to its sheets, so no lock is needed.
  let rowOptions = rowOnlyOptions(options)
  let sheetCount = summarySheetCount(path, rowOptions)
  if sheetCount == 0:
    return

  var summaries = new seq[XlSheetSummary]
  summaries[] = newSeq[XlSheetSummary](sheetCount)
  let reader = openReader(path, rowOptions)
  defer: reader.close()
  for sheet in reader.sheets:
    summaries[sheet.index] = defaultSummary()
    summaries[sheet.index].sheetIndex = sheet.index
    summaries[sheet.index].name = sheet.name

  proc collect(sheetIndex: int, row: XlStreamRow) {.gcsafe.} =
    inc summaries[sheetIndex].rows
    for cell in row.cells:
      inc summaries[sheetIndex].cells
      if not cell.isEmpty:
        noteValue(summaries[sheetIndex], cell.value)

  readSheetsParallel(path, collect, rowOptions, threadCount)
  result = summaries[]

runnableExamples:
  for item in summarizeSheetsParallel("examples/files/data.xlsx",
                                      defaultReaderOptions(), 2):
    echo item.name, ": ", item.rows, " rows"
