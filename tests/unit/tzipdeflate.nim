## Unit tests for parallel DEFLATE streamed ZIP entries.

import std/[os, random, strutils]
import zippy
import ../../src/xlsx/zipdeflate
import ../../src/xlsx/zipwriter

proc joinedBlockRoundtrip(first, second: string) =
  let joined =
    nonFinalBlock(cast[pointer](first[0].addr), first.len, DefaultDeflateLevel) &
    finalBlock(cast[pointer](second[0].addr), second.len, DefaultDeflateLevel)
  doAssert nonFinalBlock(cast[pointer](first[0].addr), first.len,
                         DefaultDeflateLevel).endsWith("\x00\x00\xff\xff") or
           nonFinalBlock(cast[pointer](first[0].addr), first.len,
                         DefaultDeflateLevel).endsWith("\x00\x00\x00\xff\xff")
  doAssert uncompress(joined, dfDeflate) == first & second

proc streamedRoundtrip(data: string, blockSize, workerCount: int) =
  let path = getTempDir() / "xl-deflate-entry.bin.zip"
  let writer = openZipWriter(path)
  var entry = writer.beginDeflatedEntry("blocks.bin", DefaultDeflateLevel,
                                        blockSize, workerCount)
  var pos = 0
  while pos < data.len:
    let take = min(blockSize + 7, data.len - pos)
    entry.writeChunk(data[pos ..< pos + take])
    inc pos, take
  entry.finishEntry()
  writer.close()

  let archive = openZip(path)
  doAssert archive.readEntry("blocks.bin") == data
  var compressionMethod = zmStored
  var flags = 0'u16
  for item in archive.entries:
    compressionMethod = item.compression
    flags = item.flags
  doAssert compressionMethod == zmDeflate
  doAssert (flags and 0x0008'u16) != 0
  archive.close()
  removeFile(path)

proc testJoinedBlocks() =
  joinedBlockRoundtrip(repeat("abc123", 500), repeat("xyz789", 500))
  var rng = initRand(1234)
  var payload = newString(9000)
  for i in 0 ..< payload.len:
    payload[i] = chr(ord('a') + rng.rand(6))
  joinedBlockRoundtrip(payload, repeat("tail", 200))

proc testEmptyAndExactBoundary() =
  streamedRoundtrip("", 16, 1)
  streamedRoundtrip(repeat("0123456789abcdef", 3), 16, 1)
  streamedRoundtrip(repeat("abc123", 100), 64, 3)

proc testLargePayloads() =
  var rng = initRand(99)
  var payload = newString(120_000)
  for i in 0 ..< payload.len:
    payload[i] = "abcdefghij"[rng.rand(9)]
  streamedRoundtrip(payload, 32_768, 3)
  streamedRoundtrip(payload, 4096, 1)

testJoinedBlocks()
testEmptyAndExactBoundary()
testLargePayloads()
echo "tzipdeflate: all parallel DEFLATE tests passed"
