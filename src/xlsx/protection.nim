#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Password hash helpers for sheet and workbook protection.
##
## SpreadsheetML uses two protection hash families:
## - legacy XOR hash stored in the `password` attribute (Excel 97-2003);
## - modern hash stored in `algorithmName`/`hashValue`/`saltValue`/`spinCount`.
##
## These helpers compute and verify hashes. They do not encrypt files; file
## encryption is handled by `offcrypto`.

import std/[base64, strutils]
import nimcrypto/[hash, sha, sha2, sysrand]

type
  XlProtectionHash* = object
    ## Modern SpreadsheetML protection hash fields.
    algorithmName*: string
    hashValue*: string
    saltValue*: string
    spinCount*: int

proc legacySheetPasswordHash*(password: string): string =
  ## Compute the legacy Excel XOR sheet/workbook password hash.
  ##
  ## The result is an uppercase 16-bit hex value, as stored in the legacy
  ## `password`/`workbookPassword` attributes.
  var h: uint32
  for i in 0..<password.len:
    let
      letter = password[i].ord.uint32 shl (i + 1)
      low = letter and 0x7fff
      high = (letter and (0x7fff shl 15)) shr 15
    h = h xor (low or high)
  let value = cast[uint16](h) xor cast[uint16](password.len) xor 0xce4b'u16
  toHex(value)

proc verifyLegacySheetPassword*(password, hashHex: string): bool =
  ## Verify a password against a legacy XOR hash hex value.
  if password.len == 0 or hashHex.len == 0:
    return false
  try:
    legacySheetPasswordHash(password).toUpperAscii == hashHex.strip.toUpperAscii
  except CatchableError:
    false

proc utf16leBytes(s: string): seq[byte] =
  ## Encode a UTF-8 Nim string as UTF-16LE bytes, without BOM.
  ## Password hashing uses UTF-16LE code units; this implementation encodes
  ## Unicode scalar values, producing surrogate pairs for code points above U+FFFF.
  var i = 0
  while i < s.len:
    let c = s[i].uint8
    var codepoint: uint32
    if (c and 0x80'u8) == 0:
      codepoint = c.uint32
      inc i
    elif (c and 0xe0'u8) == 0xc0'u8 and i + 1 < s.len:
      codepoint = ((c and 0x1f'u8).uint32 shl 6) or
                  (s[i + 1].uint8 and 0x3f'u8).uint32
      inc i, 2
    elif (c and 0xf0'u8) == 0xe0'u8 and i + 2 < s.len:
      codepoint = ((c and 0x0f'u8).uint32 shl 12) or
                  ((s[i + 1].uint8 and 0x3f'u8).uint32 shl 6) or
                  (s[i + 2].uint8 and 0x3f'u8).uint32
      inc i, 3
    elif (c and 0xf8'u8) == 0xf0'u8 and i + 3 < s.len:
      codepoint = ((c and 0x07'u8).uint32 shl 18) or
                  ((s[i + 1].uint8 and 0x3f'u8).uint32 shl 12) or
                  ((s[i + 2].uint8 and 0x3f'u8).uint32 shl 6) or
                  (s[i + 3].uint8 and 0x3f'u8).uint32
      inc i, 4
    else:
      codepoint = 0xFFFD'u32
      inc i
    if codepoint <= 0xFFFF'u32:
      result.add byte(codepoint and 0xff'u32)
      result.add byte((codepoint shr 8) and 0xff'u32)
    else:
      let v = codepoint - 0x10000'u32
      let high = 0xD800'u32 + (v shr 10)
      let low = 0xDC00'u32 + (v and 0x3FF'u32)
      result.add byte(high and 0xff'u32)
      result.add byte((high shr 8) and 0xff'u32)
      result.add byte(low and 0xff'u32)
      result.add byte((low shr 8) and 0xff'u32)

proc randomSalt(size = 16): seq[byte] =
  result = newSeq[byte](size)
  if size > 0 and randomBytes(result[0].addr, size) != size:
    raise newException(IOError, "failed to generate random salt")

proc hashWithAlgorithm(algorithmName: string, data: openArray[byte]): seq[byte] =
  case algorithmName.toUpperAscii
  of "SHA-512":
    let d = sha512.digest(data)
    result = newSeq[byte](d.data.len)
    copyMem(result[0].addr, unsafeAddr d.data[0], d.data.len)
  of "SHA-256":
    let d = sha256.digest(data)
    result = newSeq[byte](d.data.len)
    copyMem(result[0].addr, unsafeAddr d.data[0], d.data.len)
  of "SHA-384":
    let d = sha384.digest(data)
    result = newSeq[byte](d.data.len)
    copyMem(result[0].addr, unsafeAddr d.data[0], d.data.len)
  of "SHA-1":
    let d = sha1.digest(data)
    result = newSeq[byte](d.data.len)
    copyMem(result[0].addr, unsafeAddr d.data[0], d.data.len)
  else:
    raise newException(ValueError, "unsupported protection hash algorithm: " &
                       algorithmName)

proc computeModernHash(password, algorithmName: string, salt: openArray[byte],
                       spinCount: int): seq[byte] =
  if spinCount < 0 or spinCount > 10_000_000:
    raise newException(ValueError, "invalid protection spinCount: " & $spinCount)
  let pw = utf16leBytes(password)
  var data = newSeq[byte](salt.len + pw.len)
  if salt.len > 0:
    copyMem(data[0].addr, unsafeAddr salt[0], salt.len)
  if pw.len > 0:
    copyMem(data[salt.len].addr, pw[0].addr, pw.len)
  result = hashWithAlgorithm(algorithmName, data)
  var iterBuf: array[4, byte]
  for i in 0..<spinCount:
    iterBuf[0] = byte(i and 0xff)
    iterBuf[1] = byte((i shr 8) and 0xff)
    iterBuf[2] = byte((i shr 16) and 0xff)
    iterBuf[3] = byte((i shr 24) and 0xff)
    var round = newSeq[byte](result.len + 4)
    copyMem(round[0].addr, result[0].addr, result.len)
    copyMem(round[result.len].addr, iterBuf[0].addr, 4)
    result = hashWithAlgorithm(algorithmName, round)

proc makeProtectionHash*(password: string, algorithmName = "SHA-512",
                         spinCount = 100000,
                         salt: openArray[byte] = []): XlProtectionHash =
  ## Compute a modern SpreadsheetML protection hash.
  ##
  ## When `salt` is empty, a random 16-byte salt is generated.
  let actualSalt = if salt.len > 0: @salt else: randomSalt(16)
  let hashBytes = computeModernHash(password, algorithmName, actualSalt, spinCount)
  XlProtectionHash(
    algorithmName: algorithmName,
    hashValue: encode(hashBytes),
    saltValue: encode(actualSalt),
    spinCount: spinCount
  )

proc verifyProtectionHash*(password: string, hash: XlProtectionHash): bool =
  ## Verify a password against modern SpreadsheetML protection hash fields.
  if password.len == 0 or hash.hashValue.len == 0 or hash.saltValue.len == 0:
    return false
  try:
    let saltStr = decode(hash.saltValue)
    let expectedStr = decode(hash.hashValue)
    var salt = newSeq[byte](saltStr.len)
    if saltStr.len > 0:
      copyMem(salt[0].addr, saltStr[0].addr, saltStr.len)
    var expected = newSeq[byte](expectedStr.len)
    if expectedStr.len > 0:
      copyMem(expected[0].addr, expectedStr[0].addr, expectedStr.len)
    let actual = computeModernHash(password, hash.algorithmName, salt, hash.spinCount)
    if actual.len != expected.len:
      return false
    var diff: byte = 0
    for i in 0..<actual.len:
      diff = diff or (actual[i] xor expected[i])
    diff == 0
  except CatchableError:
    false
