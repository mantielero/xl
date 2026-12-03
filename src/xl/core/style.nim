#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Style values shared by the editor and the streaming writer.
##
## These are the value types extracted from the original implementation so that
## every engine (and the legacy oracle) uses the same definitions. They are plain
## objects with `Option` fields; the v2 facade builds them from keyword-style
## constructors and combines them with `+`.

import std/[options, strutils]

export options

type
  XlNumFmt* = object
    ## Represent number format.
    code*: Option[string]

  XlColor* = object
    ## Represent a color.
    ##
    ## Possible values of rgb:
    ## 6 or 8 hexdigits presents RGB or ARGB color.
    ##
    ## Possible values of indexed:
    ## `0`..`64` system default color index.
    ##
    ## Possible values of tint:
    ## `-1.0`..`1.0`.
    `auto`*: Option[bool]
    rgb*: Option[string]
    theme*: Option[int]
    indexed*: Option[int]
    tint*: Option[float]

  XlFont* = object
    ## Represent font style.
    ##
    ## Possible values of family:
    ## `0`..`14`.
    ##
    ## Possible values of underline:
    ## `""`, `"single"`, `"double"`, `"singleAccounting"`, `"doubleAccounting"`.
    ##
    ## Possible values of vertAlign:
    ## `"superscript"`, `"subscript"`, `"baseline"`.
    ##
    ## Possible values of scheme:
    ## `"major"`, `"minor"`.
    name*: Option[string]
    charset*: Option[int]
    family*: Option[int]
    size*: Option[float]
    bold*: Option[bool]
    italic*: Option[bool]
    strike*: Option[bool]
    underline*: Option[string]
    vertAlign*: Option[string]
    color*: Option[XlColor]
    scheme*: Option[string]

  XlGradient* = object
    ## Represent gradient fill style.
    ##
    ## Possible values of gradientType:
    ## `"linear"`, `"path"`.
    gradientType*: Option[string]
    degree*: Option[float]
    left*, right*, top*, bottom*: Option[float]
    stops*: seq[XlColor]

  XlPattern* = object
    ## Represent pattern fill style.
    ##
    ## Possible values of patternType:
    ## `"none"`, `"solid"`, `"mediumGray"`, `"darkGray"`, `"lightGray"`,
    ## `"darkHorizontal"`, `"darkVertical"`, `"darkDown"`, `"darkUp"`,
    ## `"darkGrid"`, `"darkTrellis"`, `"lightHorizontal"`, `"lightVertical"`,
    ## `"lightDown"`, `"lightUp"`, `"lightGrid"`, `"lightTrellis"`, `"gray125"`,
    ## `"gray0625"`.
    patternType*: Option[string]
    fgColor*: Option[XlColor]
    bgColor*: Option[XlColor]

  XlFill* = object
    ## Represent fill style.
    patternFill*: Option[XlPattern]
    gradientFill*: Option[XlGradient]

  XlAlignment* = object
    ## Represent alignment style.
    ##
    ## Possible values of horizontal:
    ## `"general"`, `"left"`, `"center"`, `"right"`, `"fill"`, `"justify"`,
    ## `"centerContinuous"`, `"distributed"`.
    ##
    ## Possible values of vertical:
    ## `"top"`, `"center"`, `"bottom"`, `"justify"`, `"distributed"`.
    ##
    ## Possible values of textRotation:
    ## `-90`..`180` or `255` (vertical text).
    horizontal*: Option[string]
    vertical*: Option[string]
    textRotation*: Option[int]
    wrapText*: Option[bool]
    shrinkToFit*: Option[bool]
    indent*: Option[int]
    relativeIndent*: Option[int]
    justifyLastLine*: Option[bool]
    readingOrder*: Option[int]
    verticalText*: Option[bool]

  XlProtection* = object
    ## Represent protection setting.
    locked*: Option[bool]
    hidden*: Option[bool]

  XlSide* = object
    ## Represent a side of border.
    ##
    ## Possible values of style:
    ## `"dashDot"`, `"dashDotDot"`, `"dashed"`, `"dotted"`, `"double"`,
    ## `"hair"`, `"medium"`, `"mediumDashDot"`, `"mediumDashDotDot"`,
    ## `"mediumDashed"`, `"slantDashDot"`, `"thick"`, `"thin"`.
    style*: Option[string]
    color*: Option[XlColor]

  XlBorder* = object
    ## Represent border style.
    outline*: Option[bool]
    diagonalUp*: Option[bool]
    diagonalDown*: Option[bool]
    left*: Option[XlSide]
    right*: Option[XlSide]
    top*: Option[XlSide]
    bottom*: Option[XlSide]
    diagonal*: Option[XlSide]
    vertical*: Option[XlSide]
    horizontal*: Option[XlSide]

  XlStyle* = object
    ## Represent all styles.
    numFmt*: XlNumFmt
    font*: XlFont
    fill*: XlFill
    border*: XlBorder
    alignment*: XlAlignment
    protection*: XlProtection

  XlRich* = tuple
    text: string
    font: XlFont

  XlRiches* = seq[XlRich]
    ## Represent rich string styles.

converter toSomeOption*[T: bool|int|float|string|XlColor|XlSide|XlPattern|XlGradient](x: T): Option[T] {.inline.} =
  ## Syntactic sugar for option type to avoid trivial `some`.
  some x
