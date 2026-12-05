#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Format registry for the constant-memory writer.
##
## The registry assigns stable ids to number formats, fonts, fills, borders and
## complete cell formats. Identical records share one id, so a writer can call
## `registerFormat` for every cell without growing the style tables. The
## resulting `xl/styles.xml` is produced by `serialize` and written to a ZIP
## part by `flush`, which is meant to be called when the writer closes.
##
## This first writer module creates styles from scratch: unknown children of an
## existing `styles.xml` (for example `dxfs` or `cellStyles`) are not yet
## carried over. The legacy save path keeps handling lossless editing.

import std/[options, strutils, tables]
import ../core/style
import ../zipwriter

runnableExamples:
  import std/[options, strutils]
  import xlsx/core/style
  var registry = newFormatRegistry()
  var bold = XlStyle(font: XlFont(bold: some(true)))
  let id = registry.registerFormat(bold)
  doAssert id == 1
  doAssert id == registry.registerFormat(bold)
  doAssert registry.serialize().contains("applyFont=\"1\"")

const
  XmlHeader* = "<?xml version=\"1.0\" encoding=\"UTF-8\" ?>\n"
    ## XML declaration used by the generated parts.
  StylesPart* = "xl/styles.xml"
    ## OPC part name of the workbook styles.
  MainNamespace = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
  FirstCustomNumFmt = 164
  BuiltinNumFmtCodes = [
    "General", "0", "0.00", "#,##0", "#,##0.00", "($#,##0_);($#,##0)",
    "($#,##0_);[Red]($#,##0)", "($#,##0.00_);($#,##0.00)", "($#,##0.00_);[Red]($#,##0.00)",
    "0%", "0.00%", "0.00E+00", "# ?/?", "# ??/??", "m/d/yy", "d-mmm-yy", "d-mmm", "mmm-yy",
    "h:mm AM/PM", "h:mm:ss AM/PM", "h:mm", "h:mm:ss", "m/d/yy h:mm", "General", "General",
    "General", "General", "General", "General", "General", "General", "General", "General",
    "General", "General", "General", "General", "(#,##0_);(#,##0)", "(#,##0_);[Red](#,##0)",
    "(#,##0.00_);(#,##0.00)", "(#,##0.00_);[Red](#,##0.00)",
    "_(* #,##0_);_(* (#,##0);_(* \"-\"_);_(@_)",
    "_($* #,##0_);_($* (#,##0);_($* \"-\"_);_(@_)",
    "_(* #,##0.00_);_(* (#,##0.00);_(* \"-\"??_);_(@_)",
    "_($* #,##0.00_);_($* (#,##0.00);_($* \"-\"??_);_(@_)",
    "mm:ss", "[h]:mm:ss", "mm:ss.0", "##0.0E+0", "@"
  ]

type
  XlFormatRegistry* = ref object
    ## Deduplicating style table for a newly created workbook.
    numFmts: OrderedTable[string, int]
    fonts: OrderedTable[XlFont, int]
    fills: OrderedTable[XlFill, int]
    borders: OrderedTable[XlBorder, int]
    formats: OrderedTable[XlStyle, int]
    fontCount: int
    fillCount: int
    borderCount: int
    xfCount: int
    nextCustomNumFmt: int

proc newFormatRegistry*(): XlFormatRegistry =
  ## Create a registry with the standard empty style records.
  ##
  ## Ids `0` (font), `0..1` (fills), `0` (border) and `0` (cell format) are the
  ## implicit defaults of a new workbook and are never returned by
  ## `registerFormat`.
  result = XlFormatRegistry(fontCount: 1, fillCount: 2, borderCount: 1,
                            xfCount: 1, nextCustomNumFmt: FirstCustomNumFmt)

proc formatCount*(registry: XlFormatRegistry): int {.inline.} =
  ## Number of `cellXfs` records, including the default record.
  registry.xfCount

proc numFmtCount*(registry: XlFormatRegistry): int {.inline.} =
  ## Number of custom number formats.
  registry.numFmts.len

proc fontCount*(registry: XlFormatRegistry): int {.inline.} =
  ## Number of font records, including the default record.
  registry.fontCount

proc fillCount*(registry: XlFormatRegistry): int {.inline.} =
  ## Number of fill records, including the two default records.
  registry.fillCount

proc borderCount*(registry: XlFormatRegistry): int {.inline.} =
  ## Number of border records, including the default record.
  registry.borderCount

proc builtinNumFmtCode*(id: int): string =
  ## Return the built-in number format for `id`, or an empty string.
  if id >= 0 and id < BuiltinNumFmtCodes.len: BuiltinNumFmtCodes[id] else: ""

proc addEscaped(result: var string, value: string, attribute: bool) =
  var special = false
  for c in value.items:
    case c
    of '&', '<', '>':
      special = true
      break
    of '"':
      if attribute:
        special = true
        break
    else:
      discard
  if not special:
    result.add(value)
    return
  for c in value.items:
    case c
    of '&': result.add("&amp;")
    of '<': result.add("&lt;")
    of '>': result.add("&gt;")
    of '"':
      if attribute: result.add("&quot;") else: result.add('"')
    else: result.add(c)

proc addAttr(result: var string, name, value: string) =
  result.add(' ')
  result.add(name)
  result.add("=\"")
  addEscaped(result, value, true)
  result.add('"')

proc addAttr(result: var string, name: string, value: int) =
  result.add(' ')
  result.add(name)
  result.add("=\"")
  result.add($value)
  result.add('"')

proc addAttr(result: var string, name: string, value: float) =
  result.add(' ')
  result.add(name)
  result.add("=\"")
  result.add($value)
  result.add('"')

proc addAttr(result: var string, name: string, value: bool) =
  result.add(' ')
  result.add(name)
  result.add("=\"")
  result.add(if value: "1" else: "0")
  result.add('"')

proc addOptAttr[T](result: var string, name: string, value: Option[T]) =
  if value.isSome:
    addAttr(result, name, value.get)

proc addColorAttrs(result: var string, color: XlColor) =
  result.addOptAttr("auto", color.`auto`)
  result.addOptAttr("rgb", color.rgb)
  result.addOptAttr("indexed", color.indexed)
  result.addOptAttr("theme", color.theme)
  result.addOptAttr("tint", color.tint)

proc addColor(result: var string, color: XlColor) =
  result.add("<color")
  addColorAttrs(result, color)
  result.add("/>")

proc addChildColor(result: var string, name: string, color: Option[XlColor]) =
  ## Write `<fgColor .../>` or `<color .../>`: the element name carries the
  ## color attributes, as in the legacy writer.
  if color.isSome:
    result.add('<')
    result.add(name)
    addColorAttrs(result, color.get)
    result.add("/>")

proc internNumFmt(registry: var XlFormatRegistry, fmt: XlNumFmt): int =
  if fmt.code.isNone:
    return 0
  let code = fmt.code.get
  for id, builtin in BuiltinNumFmtCodes:
    if code == builtin:
      return id
  if registry.numFmts.hasKey(code):
    return registry.numFmts[code]
  result = registry.nextCustomNumFmt
  inc registry.nextCustomNumFmt
  registry.numFmts[code] = result

proc internFont(registry: var XlFormatRegistry, font: XlFont): int =
  if font == default(XlFont):
    return 0
  if registry.fonts.hasKey(font):
    return registry.fonts[font]
  result = registry.fontCount
  inc registry.fontCount
  registry.fonts[font] = result

proc internFill(registry: var XlFormatRegistry, fill: XlFill): int =
  if fill == default(XlFill):
    return 0
  if registry.fills.hasKey(fill):
    return registry.fills[fill]
  result = registry.fillCount
  inc registry.fillCount
  registry.fills[fill] = result

proc internBorder(registry: var XlFormatRegistry, border: XlBorder): int =
  if border == default(XlBorder):
    return 0
  if registry.borders.hasKey(border):
    return registry.borders[border]
  result = registry.borderCount
  inc registry.borderCount
  registry.borders[border] = result

proc numFmtIdOf(registry: XlFormatRegistry, fmt: XlNumFmt): int =
  if fmt.code.isNone:
    return 0
  let code = fmt.code.get
  for id, builtin in BuiltinNumFmtCodes:
    if code == builtin:
      return id
  if registry.numFmts.hasKey(code): registry.numFmts[code] else: 0

proc fontIdOf(registry: XlFormatRegistry, font: XlFont): int =
  if font == default(XlFont): 0 else: registry.fonts.getOrDefault(font, 0)

proc fillIdOf(registry: XlFormatRegistry, fill: XlFill): int =
  if fill == default(XlFill): 0 else: registry.fills.getOrDefault(fill, 0)

proc borderIdOf(registry: XlFormatRegistry, border: XlBorder): int =
  if border == default(XlBorder): 0 else: registry.borders.getOrDefault(border, 0)

proc registerFormat*(registry: var XlFormatRegistry, style: XlStyle): int =
  ## Register `style` and return its `cellXfs` index.
  ##
  ## Calling this procedure twice with the same style returns the same index
  ## and does not add a new record to any style table.
  if registry.formats.hasKey(style):
    return registry.formats[style]
  discard registry.internNumFmt(style.numFmt)
  discard registry.internFont(style.font)
  discard registry.internFill(style.fill)
  discard registry.internBorder(style.border)
  result = registry.xfCount
  inc registry.xfCount
  registry.formats[style] = result

proc addValuedChild[T](result: var string, name: string, value: Option[T]) =
  if value.isSome:
    result.add('<')
    result.add(name)
    addAttr(result, "val", value.get)
    result.add("/>")

proc addFontProperties(result: var string, font: XlFont, forRun = false) =
  ## Append the child elements shared by `<font>` and `<rPr>`.
  addValuedChild(result, if forRun: "rFont" else: "name", font.name)
  addValuedChild(result, "charset", font.charset)
  addValuedChild(result, "family", font.family)
  addValuedChild(result, "sz", font.size)
  if font.bold.isSome:
    result.add(if font.bold.get: "<b/>" else: "<b val=\"0\"/>")
  if font.italic.isSome:
    result.add(if font.italic.get: "<i/>" else: "<i val=\"0\"/>")
  if font.strike.isSome:
    result.add(if font.strike.get: "<strike/>" else: "<strike val=\"0\"/>")
  addValuedChild(result, "vertAlign", font.vertAlign)
  addChildColor(result, "color", font.color)
  addValuedChild(result, "scheme", font.scheme)
  if font.underline.isSome and font.underline.get.len > 0:
    result.add("<u")
    if font.underline.get notin ["", "single"]:
      addAttr(result, "val", font.underline.get)
    result.add("/>")

proc addFont(result: var string, font: XlFont) =
  result.add("<font>")
  result.addFontProperties(font)
  result.add("</font>")

proc addFill(result: var string, fill: XlFill) =
  result.add("<fill>")
  if fill.patternFill.isSome:
    let pattern = fill.patternFill.get
    result.add("<patternFill")
    result.addOptAttr("patternType", pattern.patternType)
    if pattern.fgColor.isNone and pattern.bgColor.isNone:
      result.add("/>")
    else:
      result.add('>')
      addChildColor(result, "fgColor", pattern.fgColor)
      addChildColor(result, "bgColor", pattern.bgColor)
      result.add("</patternFill>")
  if fill.gradientFill.isSome:
    let gradient = fill.gradientFill.get
    result.add("<gradientFill")
    result.addOptAttr("type", gradient.gradientType)
    result.addOptAttr("degree", gradient.degree)
    result.addOptAttr("left", gradient.left)
    result.addOptAttr("right", gradient.right)
    result.addOptAttr("top", gradient.top)
    result.addOptAttr("bottom", gradient.bottom)
    if gradient.stops.len == 0:
      result.add("/>")
    else:
      result.add('>')
      for i, color in gradient.stops:
        result.add("<stop")
        addAttr(result, "position", i)
        result.add('>')
        addColor(result, color)
        result.add("</stop>")
      result.add("</gradientFill>")
  result.add("</fill>")

proc addSide(result: var string, name: string, side: Option[XlSide]) =
  if side.isNone:
    return
  result.add('<')
  result.add(name)
  result.addOptAttr("style", side.get.style)
  if side.get.color.isNone:
    result.add("/>")
  else:
    result.add('>')
    addChildColor(result, "color", side.get.color)
    result.add("</")
    result.add(name)
    result.add('>')

proc addBorder(result: var string, border: XlBorder) =
  result.add("<border")
  result.addOptAttr("outline", border.outline)
  result.addOptAttr("diagonalUp", border.diagonalUp)
  result.addOptAttr("diagonalDown", border.diagonalDown)
  if border.left.isNone and border.right.isNone and border.top.isNone and
      border.bottom.isNone and border.diagonal.isNone and
      border.vertical.isNone and border.horizontal.isNone:
    result.add("/>")
    return
  result.add('>')
  addSide(result, "left", border.left)
  addSide(result, "right", border.right)
  addSide(result, "top", border.top)
  addSide(result, "bottom", border.bottom)
  addSide(result, "diagonal", border.diagonal)
  addSide(result, "vertical", border.vertical)
  addSide(result, "horizontal", border.horizontal)
  result.add("</border>")

proc addAlignment(result: var string, alignment: XlAlignment) =
  result.add("<alignment")
  result.addOptAttr("horizontal", alignment.horizontal)
  result.addOptAttr("vertical", alignment.vertical)
  result.addOptAttr("wrapText", alignment.wrapText)
  result.addOptAttr("shrinkToFit", alignment.shrinkToFit)
  result.addOptAttr("indent", alignment.indent)
  result.addOptAttr("relativeIndent", alignment.relativeIndent)
  result.addOptAttr("justifyLastLine", alignment.justifyLastLine)
  result.addOptAttr("readingOrder", alignment.readingOrder)
  if alignment.verticalText.isSome and alignment.verticalText.get:
    addAttr(result, "textRotation", 255)
  elif alignment.textRotation.isSome:
    let rotation = alignment.textRotation.get
    addAttr(result, "textRotation", if rotation < 0: abs(rotation) + 90 else: rotation)
  result.add("/>")

proc addProtection(result: var string, protection: XlProtection) =
  result.add("<protection")
  result.addOptAttr("locked", protection.locked)
  result.addOptAttr("hidden", protection.hidden)
  result.add("/>")

proc addXf(registry: XlFormatRegistry, result: var string, style: XlStyle) =
  result.add("<xf")
  addAttr(result, "numFmtId", registry.numFmtIdOf(style.numFmt))
  addAttr(result, "fontId", registry.fontIdOf(style.font))
  addAttr(result, "fillId", registry.fillIdOf(style.fill))
  addAttr(result, "borderId", registry.borderIdOf(style.border))
  addAttr(result, "xfId", 0)
  if style.numFmt != default(XlNumFmt): addAttr(result, "applyNumberFormat", true)
  if style.font != default(XlFont): addAttr(result, "applyFont", true)
  if style.fill != default(XlFill): addAttr(result, "applyFill", true)
  if style.border != default(XlBorder): addAttr(result, "applyBorder", true)
  let hasAlignment = style.alignment != default(XlAlignment)
  let hasProtection = style.protection != default(XlProtection)
  if hasAlignment: addAttr(result, "applyAlignment", true)
  if hasProtection: addAttr(result, "applyProtection", true)
  if not hasAlignment and not hasProtection:
    result.add("/>")
    return
  result.add('>')
  if hasAlignment: addAlignment(result, style.alignment)
  if hasProtection: addProtection(result, style.protection)
  result.add("</xf>")

proc serialize*(registry: XlFormatRegistry): string =
  ## Build the complete `xl/styles.xml` part.
  ##
  ## Records are emitted in insertion order, which is also the order of the
  ## ids returned by `registerFormat`.
  result = newStringOfCap(256 + registry.formats.len * 160 +
                          registry.fonts.len * 96 + registry.fills.len * 96 +
                          registry.borders.len * 96 + registry.numFmts.len * 80)
  result.add(XmlHeader)
  result.add("<styleSheet xmlns=\"")
  result.add(MainNamespace)
  result.add("\">")

  if registry.numFmts.len > 0:
    result.add("<numFmts")
    addAttr(result, "count", registry.numFmts.len)
    result.add('>')
    for code, id in registry.numFmts:
      result.add("<numFmt")
      addAttr(result, "numFmtId", id)
      addAttr(result, "formatCode", code)
      result.add("/>")
    result.add("</numFmts>")

  result.add("<fonts")
  addAttr(result, "count", registry.fontCount)
  result.add("><font/>")
  for font in registry.fonts.keys:
    addFont(result, font)
  result.add("</fonts>")

  result.add("<fills")
  addAttr(result, "count", registry.fillCount)
  result.add("><fill><patternFill patternType=\"none\"/></fill>" &
             "<fill><patternFill patternType=\"none\"/></fill>")
  for fill in registry.fills.keys:
    addFill(result, fill)
  result.add("</fills>")

  result.add("<borders")
  addAttr(result, "count", registry.borderCount)
  result.add("><border/>")
  for border in registry.borders.keys:
    addBorder(result, border)
  result.add("</borders>")

  result.add("<cellXfs")
  addAttr(result, "count", registry.xfCount)
  result.add("><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\" xfId=\"0\"/>")
  for style in registry.formats.keys:
    addXf(registry, result, style)
  result.add("</cellXfs></styleSheet>")

proc serializeFont*(font: XlFont): string =
  ## Serialize one `<font>` record for use by style editors.
  addFont(result, font)

proc serializeFontProperties*(font: XlFont, forRun = false): string =
  ## Serialize the child elements of a `<font>` or `<rPr>` record.
  ## `forRun` selects the `rFont` element used by rich-string runs.
  result.addFontProperties(font, forRun)

proc serializeFill*(fill: XlFill): string =
  ## Serialize one `<fill>` record for use by style editors.
  addFill(result, fill)

proc serializeBorder*(border: XlBorder): string =
  ## Serialize one `<border>` record for use by style editors.
  addBorder(result, border)

proc serializeAlignment*(alignment: XlAlignment): string =
  ## Serialize one `<alignment>` record for use by style editors.
  addAlignment(result, alignment)

proc serializeProtection*(protection: XlProtection): string =
  ## Serialize one `<protection>` record for use by style editors.
  addProtection(result, protection)

proc serializeNumFmt*(id: int, code: string): string =
  ## Serialize one `<numFmt>` record for use by style editors.
  result = "<numFmt"
  addAttr(result, "numFmtId", id)
  addAttr(result, "formatCode", code)
  result.add "/>"

proc flush*(registry: XlFormatRegistry, writer: XlZipWriter) =
  ## Write `xl/styles.xml` to `writer`; call this before closing the archive.
  writer.addEntry(StylesPart, registry.serialize())

# ----------------------------------------------------------------------------
# Appending to an existing styles.xml
# ----------------------------------------------------------------------------

proc seedCounts*(registry: XlFormatRegistry, fontCount, fillCount,
                 borderCount, xfCount, nextCustomNumFmt: int) =
  ## Seed the registry so newly registered records get ids after the ones that
  ## already exist in an opened file's `styles.xml`.
  registry.fontCount = max(1, fontCount)
  registry.fillCount = max(2, fillCount)
  registry.borderCount = max(1, borderCount)
  registry.xfCount = max(1, xfCount)
  registry.nextCustomNumFmt = max(FirstCustomNumFmt, nextCustomNumFmt)

proc appendedNumFmts*(registry: XlFormatRegistry): string =
  ## `<numFmt>` fragments for the custom number formats registered here.
  for code, id in registry.numFmts:
    result.add serializeNumFmt(id, code)

proc appendedFonts*(registry: XlFormatRegistry): string =
  ## `<font>` fragments for the fonts registered here.
  for font in registry.fonts.keys:
    addFont(result, font)

proc appendedFills*(registry: XlFormatRegistry): string =
  ## `<fill>` fragments for the fills registered here.
  for fill in registry.fills.keys:
    addFill(result, fill)

proc appendedBorders*(registry: XlFormatRegistry): string =
  ## `<border>` fragments for the borders registered here.
  for border in registry.borders.keys:
    addBorder(result, border)

proc appendedXfs*(registry: XlFormatRegistry): string =
  ## `<xf>` fragments for the `cellXfs` records registered here.
  for style in registry.formats.keys:
    addXf(registry, result, style)

proc addedFontCount*(registry: XlFormatRegistry): int {.inline.} = registry.fonts.len
proc addedFillCount*(registry: XlFormatRegistry): int {.inline.} = registry.fills.len
proc addedBorderCount*(registry: XlFormatRegistry): int {.inline.} = registry.borders.len
proc addedXfCount*(registry: XlFormatRegistry): int {.inline.} = registry.formats.len
proc addedNumFmtCount*(registry: XlFormatRegistry): int {.inline.} = registry.numFmts.len
