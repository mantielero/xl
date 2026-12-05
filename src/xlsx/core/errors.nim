#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Error hierarchy shared by every part of the library.
##
## `XlError` is the common base. The v2 API raises the more specific subtypes so
## callers can distinguish format problems, limit violations, password failures
## and I/O failures.

type
  XlError* = object of CatchableError
    ## Base error for the library.

  XlFormatError* = object of XlError
    ## The input is not valid OOXML or is structurally inconsistent.

  XlLimitError* = object of XlError
    ## A configured limit (size, depth, entry count, ...) was exceeded.

  XlPasswordError* = object of XlError
    ## The password is missing, wrong or the encryption is unsupported.

  XlIoError* = object of XlError
    ## A file could not be read, written or renamed.
