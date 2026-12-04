#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Deduplicating style table for the editor.
##
## Wraps the streaming writer's `XlFormatRegistry` (which deduplicates fonts,
## fills, borders, number formats and `cellXfs` records) and tracks how many
## `cellXfs` records already existed in an opened file. New formats registered
## by the editor therefore get ids that come *after* the existing ones, so cells
## that were not edited keep pointing at their original styles.
##
## Reading/writing the original `styles.xml` records byte-preservingly belongs to
## the serialization step; this module only manages the id space and dedupe.

import ../writer/styles as writerStyles
import ../core/style

type
  XlStyleTable* = ref object
    ## Style ids for the editor, built on top of a format registry.
    registry*: writerStyles.XlFormatRegistry
    baseCount*: int
      ## Number of `cellXfs` records that already exist in the opened file.
    nextId*: int
      ## Next `cellXfs` id to assign to a newly registered style.

proc newStyleTable*(existingCount = 1): XlStyleTable =
  ## Create a style table whose first new id is `existingCount`.
  ##
  ## `existingCount` is the number of `cellXfs` records in the opened file
  ## (1 for a brand-new workbook). Newly registered styles are numbered from
  ## there, so existing cell style indices remain valid.
  result = XlStyleTable(
    registry: writerStyles.newFormatRegistry(),
    baseCount: max(1, existingCount),
    nextId: max(1, existingCount))

proc existingCount*(table: XlStyleTable): int {.inline.} =
  ## Number of style records that pre-existed (not registered here).
  table.baseCount

proc count*(table: XlStyleTable): int {.inline.} =
  ## Total number of `cellXfs` records after the editor's additions.
  table.nextId

proc register*(table: XlStyleTable, style: XlStyle): int =
  ## Return the id of `style`, registering it once (deduplicated).
  ##
  ## The default (empty) style is always id 0. A repeated style returns the same
  ## id it got the first time.
  if style == default(XlStyle):
    return 0
  let registered = table.registry.registerFormat(style)
  # The registry numbers from 1; shift by the existing base so ids start after
  # the file's own records.
  result = table.baseCount + registered
  if result >= table.nextId:
    table.nextId = result + 1
