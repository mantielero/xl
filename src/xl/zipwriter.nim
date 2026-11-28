#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## ZIP writer used by lossless saves.
##
## `addRaw` copies already-compressed bytes from a source archive without
## inflating or recompressing them. `addEntry` compresses new content with
## zippy. Local headers always carry the final CRC and sizes, so data
## descriptors are never emitted; the decompressed part bytes are unchanged.

import std/[syncio, tables]
import zippy
import ./zipio
export zipio

const
  flagDataDescriptor = 0x0008'u16
    ## General-purpose bit 3: CRC and sizes follow the entry data.

runnableExamples:
  import std/os
  let temp = getTempDir() / "xl-zipwriter-example.zip"
  let writer = openZipWriter(temp)
  writer.addEntry("hello.txt", "hello world")
  var streamed = writer.beginEntry("streamed.txt")
  streamed.writeChunk("stream")
  streamed.writeChunk("ed")
  streamed.finishEntry()
  writer.close()
  let archive = openZip(temp)
  doAssert archive.readEntry("hello.txt") == "hello world"
  doAssert archive.readEntry("streamed.txt") == "streamed"
  archive.close()
  removeFile(temp)

type
  XlZipWriter* = ref object
    file: File
    path: string
    offsets: Table[string, uint32]
    names: seq[string]
    crcValues: seq[uint32]
    compSizes: seq[uint32]
    uncompSizes: seq[uint32]
    methods: seq[uint16]
    flags: seq[uint16]
    localOffsets: seq[uint32]
    closed: bool

  XlZipStreamEntry* = object
    ## An open ZIP entry whose content is written in bounded chunks.
    ##
    ## The local header uses bit 3 of the general-purpose flags, so sizes and
    ## CRC are written in a data descriptor when `finishEntry` is called. Only
    ## stored entries are streamable: the installed `zippy` package exposes no
    ## incremental deflate API.
    writer: XlZipWriter
    name: string
    offset: uint32
    crc: XlCrc32
    size: int
    finished: bool

proc put16(value: uint16): string =
  result = newString(2)
  result[0] = char(value and 0xff'u16)
  result[1] = char((value shr 8) and 0xff'u16)

proc put32(value: uint32): string =
  result = newString(4)
  for i in 0 ..< 4:
    result[i] = char((value shr (8 * i)) and 0xff'u32)

proc checked32(value: int, what: string): uint32 =
  if value < 0 or value > int(high(uint32)):
    raise newException(XlZipLimitError,
      what & " does not fit in a classic ZIP entry; ZIP64 writing is not implemented")
  uint32(value)

proc openZipWriter*(path: string): XlZipWriter =
  ## Create or truncate `path` and start a new ZIP archive.
  result = XlZipWriter(path: path)
  try:
    result.file = syncio.open(path, fmWrite)
  except IOError as ex:
    raise newException(XlZipLimitError, "cannot create ZIP file: " & ex.msg)

proc writeLocalHeader(writer: XlZipWriter, name: string, compression: uint16,
                      crc, compressedSize, uncompressedSize: uint32,
                      flags: uint16 = 0'u16) =
  var header = ""
  header.add put32(0x04034b50'u32)
  header.add put16(20'u16) # version needed
  header.add put16(flags)
  header.add put16(compression)
  header.add put16(0'u16) # time
  header.add put16(0'u16) # date
  header.add put32(crc)
  header.add put32(compressedSize)
  header.add put32(uncompressedSize)
  header.add put16(uint16(name.len))
  header.add put16(0'u16) # extra length
  header.add name
  writer.file.write(header)

proc register(writer: XlZipWriter, name: string, compression: uint16,
              crc: uint32, compressedSize, uncompressedSize: int,
              offset: uint32, flags: uint16 = 0'u16) =
  if name.len == 0:
    raise newException(XlZipFormatError, "ZIP entry has an empty name")
  if name in writer.offsets:
    raise newException(XlZipFormatError, "duplicate ZIP entry: " & name)
  writer.offsets[name] = offset
  writer.names.add name
  writer.crcValues.add crc
  writer.compSizes.add checked32(compressedSize, "compressed size")
  writer.uncompSizes.add checked32(uncompressedSize, "uncompressed size")
  writer.methods.add compression
  writer.flags.add flags
  writer.localOffsets.add offset

proc addRaw*(writer: XlZipWriter, name: string, raw: XlZipRawData,
             crc: uint32, uncompressedSize: int) =
  ## Copy an entry's compressed bytes verbatim from a source archive.
  if writer.closed:
    raise newException(XlZipFormatError, "ZIP writer is closed")
  let offset = uint32(writer.file.getFilePos())
  writer.writeLocalHeader(name,
    (if raw.len == uncompressedSize: 0'u16 else: 8'u16),
    crc, checked32(raw.len, "compressed size"),
    checked32(uncompressedSize, "uncompressed size"))
  if raw.len > 0:
    discard writer.file.writeBuffer(raw.data, raw.len)
  writer.register(name,
    (if raw.len == uncompressedSize: 0'u16 else: 8'u16),
    crc, raw.len, uncompressedSize, offset)

proc addEntry*(writer: XlZipWriter, name, content: string,
               level = DefaultCompression, stored = false) =
  ## Add `content` as a stored or deflated entry.
  if writer.closed:
    raise newException(XlZipFormatError, "ZIP writer is closed")
  let compression = if stored: 0'u16 else: 8'u16
  let payload = if stored: content else: compress(content, level, dfDeflate)
  let offset = uint32(writer.file.getFilePos())
  writer.writeLocalHeader(name, compression, zipCrc32(content),
    checked32(payload.len, "compressed size"),
    checked32(content.len, "uncompressed size"))
  if payload.len > 0:
    discard writer.file.writeBuffer(cast[pointer](payload[0].addr), payload.len)
  writer.register(name, compression, zipCrc32(content), payload.len, content.len, offset)

proc beginEntry*(writer: XlZipWriter, name: string): XlZipStreamEntry =
  ## Start a stored ZIP entry whose bytes will be supplied by `writeChunk`.
  ##
  ## The local header carries bit 3, so the final CRC and sizes are written in
  ## a data descriptor by `finishEntry`. This is the constant-memory path used
  ## by the streaming worksheet writer.
  if writer.closed:
    raise newException(XlZipFormatError, "ZIP writer is closed")
  if name.len == 0:
    raise newException(XlZipFormatError, "ZIP entry has an empty name")
  if name in writer.offsets:
    raise newException(XlZipFormatError, "duplicate ZIP entry: " & name)
  let offset = uint32(writer.file.getFilePos())
  writer.writeLocalHeader(name, 0'u16, 0'u32, 0'u32, 0'u32,
                          flagDataDescriptor)
  result = XlZipStreamEntry(writer: writer, name: name, offset: offset,
                            crc: initXlCrc32())

proc writeChunk*(entry: var XlZipStreamEntry, chunk: string) =
  ## Append one bounded chunk to an open streamed entry.
  if entry.finished or entry.writer.closed:
    raise newException(XlZipFormatError, "streamed ZIP entry is closed")
  if chunk.len == 0:
    return
  entry.crc.update(chunk)
  entry.size += chunk.len
  discard entry.writer.file.writeBuffer(cast[pointer](chunk[0].addr), chunk.len)

proc finishEntry*(entry: var XlZipStreamEntry) =
  ## Write the data descriptor and register the completed entry.
  if entry.finished or entry.writer.closed:
    raise newException(XlZipFormatError, "streamed ZIP entry is closed")
  let
    crc = entry.crc.value()
    size = checked32(entry.size, "streamed ZIP entry size")
  var descriptor = ""
  descriptor.add put32(0x08074b50'u32)
  descriptor.add put32(crc)
  descriptor.add put32(size)
  descriptor.add put32(size)
  entry.writer.file.write(descriptor)
  entry.writer.register(entry.name, 0'u16, crc, entry.size, entry.size,
                        entry.offset, flagDataDescriptor)
  entry.finished = true

proc abort*(writer: XlZipWriter) =
  ## Close the output file without writing a central directory.
  if not writer.closed:
    writer.file.close()
    writer.closed = true

proc close*(writer: XlZipWriter) =
  ## Flush the central directory and close the output file.
  if writer.closed:
    return
  let centralStart = uint32(writer.file.getFilePos())
  for i, name in writer.names:
    var header = ""
    header.add put32(0x02014b50'u32)
    header.add put16(20'u16) # version made by
    header.add put16(20'u16) # version needed
    header.add put16(writer.flags[i])
    header.add put16(writer.methods[i])
    header.add put16(0'u16) # time
    header.add put16(0'u16) # date
    header.add put32(writer.crcValues[i])
    header.add put32(writer.compSizes[i])
    header.add put32(writer.uncompSizes[i])
    header.add put16(uint16(name.len))
    header.add put16(0'u16) # extra length
    header.add put16(0'u16) # comment length
    header.add put16(0'u16) # disk number
    header.add put16(0'u16) # internal attributes
    header.add put32(0'u32) # external attributes
    header.add put32(writer.localOffsets[i])
    header.add name
    writer.file.write(header)
  let centralSize = uint32(writer.file.getFilePos()) - centralStart
  var eocd = ""
  eocd.add put32(0x06054b50'u32)
  eocd.add put16(0'u16)
  eocd.add put16(0'u16)
  eocd.add put16(uint16(writer.names.len))
  eocd.add put16(uint16(writer.names.len))
  eocd.add put32(centralSize)
  eocd.add put32(centralStart)
  eocd.add put16(0'u16)
  writer.file.write(eocd)
  writer.file.close()
  writer.closed = true
