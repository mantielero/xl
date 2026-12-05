#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Shared rich-string support for the streaming reader and writer.
##
## Rich strings are sequences of runs: each run carries text and the font
## properties from its `<rPr>` element. The parser consumes tokenizer events,
## so it works both on a complete `<si>` fragment and on the worksheet stream
## of an `<is>` cell. Namespaces are compared by local name.

import std/[options, strutils]
import ./core/style
import ./xmlio/tokenizer
import ./writer/styles as styleWriter
export style

runnableExamples:
  import std/[options, strutils]
  import xlsx/core/style
  var runs: XlRiches = @[(text: "bold", font: XlFont(bold: some(true)))]
  doAssert richTextValue(runs) == "bold"
  doAssert "<rPr><b/></rPr>" in serializeRichText(runs, "is")

type
  XlRichTextState* = object
    ## Tokenizer state while collecting `<r><rPr>...<t>` runs.
    inRun*: bool
    inProperties*: bool
    inText*: bool
    phoneticDepth*: int
    runText*: string
    runFont*: XlFont
    runs*: XlRiches
    hasRuns*: bool

proc newRichTextState*(): XlRichTextState =
  ## Create an empty rich-text collector.
  result = XlRichTextState()

proc sliceEquals(slice: XlSlice, value: string): bool =
  if slice.len != value.len:
    return false
  for i in 0 ..< value.len:
    if slice.data[i] != byte(value[i]):
      return false
  true

proc localIs(token: XlXmlToken, name: string): bool {.inline.} =
  sliceEquals(token.localName, name)

proc attrSlice(token: XlXmlToken, name: string): XlSlice =
  for attr in token.attrs:
    if sliceEquals(attr.localName, name):
      return attr.value
  result.data = nil
  result.len = 0

proc attrString(token: XlXmlToken, name: string): string =
  let slice = token.attrSlice(name)
  if slice.len == 0: "" else: slice.sliceString

proc attrBool(token: XlXmlToken, name: string, default: bool): bool =
  let value = token.attrString(name).strip().toLowerAscii
  case value
  of "": default
  of "1", "true": true
  of "0", "false": false
  else: default

proc attrInt(token: XlXmlToken, name: string): Option[int] =
  let value = token.attrString(name)
  if value.len == 0:
    return none(int)
  try:
    some(parseInt(value))
  except ValueError:
    none(int)

proc attrFloat(token: XlXmlToken, name: string): Option[float] =
  let value = token.attrString(name)
  if value.len == 0:
    return none(float)
  try:
    some(parseFloat(value))
  except ValueError:
    none(float)

proc applyFontColor(token: XlXmlToken, font: var XlFont) =
  let autoText = token.attrString("auto")
  let rgbText = token.attrString("rgb")
  var color = XlColor(
    `auto`: if autoText.len > 0: some(token.attrBool("auto", false))
            else: none(bool),
    rgb: if rgbText.len > 0: some(rgbText) else: none(string),
    theme: token.attrInt("theme"),
    indexed: token.attrInt("indexed"),
    tint: token.attrFloat("tint"))
  if color == default(XlColor):
    font.color = none(XlColor)
  else:
    font.color = some(color)

proc applyFontChild(token: XlXmlToken, font: var XlFont) =
  ## Read one child of `<rPr>` into `font`.
  if token.localIs("rFont") or token.localIs("name"):
    font.name = some(token.attrString("val"))
  elif token.localIs("charset"):
    font.charset = token.attrInt("val")
  elif token.localIs("family"):
    font.family = token.attrInt("val")
  elif token.localIs("sz"):
    font.size = token.attrFloat("val")
  elif token.localIs("b"):
    font.bold = some(token.attrBool("val", true))
  elif token.localIs("i"):
    font.italic = some(token.attrBool("val", true))
  elif token.localIs("strike"):
    font.strike = some(token.attrBool("val", true))
  elif token.localIs("u"):
    let value = token.attrString("val")
    font.underline = some(if value.len > 0: value else: "single")
  elif token.localIs("vertAlign"):
    font.vertAlign = some(token.attrString("val"))
  elif token.localIs("color"):
    token.applyFontColor(font)
  elif token.localIs("scheme"):
    font.scheme = some(token.attrString("val"))

proc observeRichToken*(token: XlXmlToken, state: var XlRichTextState,
                       output: var string) =
  ## Consume one tokenizer event, appending decoded text to `output`.
  ##
  ## Text outside `<r>` stays in `output` only; text inside a run is also
  ## recorded in `state.runs`. Phonetic `<rPh>` content is always ignored.
  case token.kind
  of xtStart:
    if token.localIs("rPh"):
      inc state.phoneticDepth
      return
    if state.phoneticDepth > 0:
      return
    if token.localIs("r"):
      if not state.inRun:
        state.inRun = true
        state.hasRuns = true
        state.runText = ""
        state.runFont = default(XlFont)
      return
    if state.inRun and token.localIs("rPr"):
      state.inProperties = true
      return
    if state.inProperties:
      token.applyFontChild(state.runFont)
      return
    if token.localIs("t"):
      state.inText = true
  of xtEnd:
    if token.localIs("rPh"):
      if state.phoneticDepth > 0:
        dec state.phoneticDepth
      return
    if state.phoneticDepth > 0:
      return
    if token.localIs("rPr") and state.inProperties:
      state.inProperties = false
      return
    if token.localIs("t") and state.inText:
      state.inText = false
      return
    if token.localIs("r") and state.inRun:
      state.runs.add (text: state.runText, font: state.runFont)
      state.inRun = false
      state.runText = ""
      state.runFont = default(XlFont)
  of xtText, xtCData:
    if state.inText and state.phoneticDepth == 0:
      output.add token.text.sliceString
      if state.inRun:
        state.runText.add token.text.sliceString
  else:
    discard

proc collectRichText*(tokenizer: XlXmlTokenizer, state: var XlRichTextState,
                      output: var string) =
  ## Drain a tokenizer holding one `<si>` fragment into text and runs.
  while true:
    let token = tokenizer.next()
    case token.kind
    of xtEof, xtNeedMore: break
    else: token.observeRichToken(state, output)

proc richTextValue*(runs: XlRiches): string =
  ## Concatenate the text of all runs.
  for run in runs:
    result.add run.text

proc escapeRichText(value: string): string =
  result = newStringOfCap(value.len + 16)
  for c in value:
    case c
    of '&': result.add "&amp;"
    of '<': result.add "&lt;"
    of '>': result.add "&gt;"
    of '"': result.add "&quot;"
    of '\'': result.add "&apos;"
    else: result.add c

proc needsPreserve(value: string): bool {.inline.} =
  value.len > 0 and (value[0] == ' ' or value[^1] == ' ' or
    value.contains('\t') or value.contains('\n') or value.contains('\r'))

proc serializeRichText*(runs: XlRiches, tag: string): string =
  ## Serialize runs as `<tag>...</tag>`, where `tag` is `is` or `si`.
  result = "<" & tag & ">"
  for run in runs:
    result.add "<r>"
    if run.font != default(XlFont):
      result.add "<rPr>"
      result.add styleWriter.serializeFontProperties(run.font, forRun = true)
      result.add "</rPr>"
    result.add "<t"
    if needsPreserve(run.text):
      result.add " xml:space=\"preserve\""
    result.add '>'
    result.add escapeRichText(run.text)
    result.add "</t></r>"
  result.add "</" & tag & ">"
