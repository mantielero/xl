#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#====================================================================

## Sheet features for the editor: data validation first.
##
## Types and serialization live in the `book` layer (which may not import the
## streaming modules) so the editor can emit schema-ordered fragments without
## depending on the reader or writer. Formula text is `_xlfn.`-qualified the
## same way the streaming writer does it.

import ../formula/future

type
  XlValidationType* = enum
    ## `<dataValidation type="...">`.
    xvtNone, xvtWhole, xvtDecimal, xvtDate, xvtTime, xvtTextLength, xvtList,
    xvtCustom

  XlValidationOperator* = enum
    ## `<dataValidation operator="...">`.
    xvoNone, xvoBetween, xvoNotBetween, xvoEqual, xvoNotEqual, xvoGreaterThan,
    xvoLessThan, xvoGreaterThanOrEqual, xvoLessThanOrEqual

  XlValidationErrorStyle* = enum
    ## `<dataValidation errorStyle="...">`.
    xvesStop, xvesWarning, xvesInformation

  XlValidation* = object
    ## A single `<dataValidation>` rule.
    sqref*: string
      ## Comma-separated A1 ranges the rule applies to (e.g. `"A1:A10"`).
    kind*: XlValidationType
      ## The validation type.
    operator*: XlValidationOperator
      ## The comparison operator (range/integer types only).
    allowBlank*: bool
      ## Allow blank cells.
    showDropDown*: bool
      ## Raw OOXML `showDropDown`; `true` suppresses the in-cell dropdown.
    showInputMessage*: bool
      ## Show the input message.
    showErrorMessage*: bool
      ## Show the error message.
    promptTitle*, prompt*: string
      ## Input-message title and text.
    errorTitle*, error*: string
      ## Error-message title and text.
    errorStyle*: XlValidationErrorStyle
      ## The error style.
    formula1*, formula2*: string
      ## Validation formulas or literals.

proc validationTypeXml(v: XlValidationType): string =
  case v
  of xvtNone: ""
  of xvtWhole: "whole"
  of xvtDecimal: "decimal"
  of xvtDate: "date"
  of xvtTime: "time"
  of xvtTextLength: "textLength"
  of xvtList: "list"
  of xvtCustom: "custom"

proc validationOperatorXml(v: XlValidationOperator): string =
  case v
  of xvoNone: ""
  of xvoBetween: "between"
  of xvoNotBetween: "notBetween"
  of xvoEqual: "equal"
  of xvoNotEqual: "notEqual"
  of xvoGreaterThan: "greaterThan"
  of xvoLessThan: "lessThan"
  of xvoGreaterThanOrEqual: "greaterThanOrEqual"
  of xvoLessThanOrEqual: "lessThanOrEqual"

proc validationErrorStyleXml(v: XlValidationErrorStyle): string =
  case v
  of xvesStop: "stop"
  of xvesWarning: "warning"
  of xvesInformation: "information"

proc addAttrText(result: var string, name, value: string) =
  if value.len == 0: return
  result.add ' '
  result.add name
  result.add "=\""
  for c in value:
    case c
    of '&': result.add "&amp;"
    of '<': result.add "&lt;"
    of '>': result.add "&gt;"
    of '"': result.add "&quot;"
    else: result.add c
  result.add '"'

proc addBoolAttr(result: var string, name: string, value: bool) =
  if value:
    result.add ' '
    result.add name
    result.add "=\"1\""

proc addEscapedText(result: var string, text: string) =
  for c in text:
    case c
    of '&': result.add "&amp;"
    of '<': result.add "&lt;"
    of '>': result.add "&gt;"
    else: result.add c

proc dataValidationXml(v: XlValidation): string =
  ## Serialize one `<dataValidation>`.
  result.add "<dataValidation"
  result.addAttrText("type", validationTypeXml(v.kind))
  result.addAttrText("operator", validationOperatorXml(v.operator))
  result.addBoolAttr("allowBlank", v.allowBlank)
  result.addBoolAttr("showDropDown", v.showDropDown)
  result.addBoolAttr("showInputMessage", v.showInputMessage)
  result.addBoolAttr("showErrorMessage", v.showErrorMessage)
  if v.errorStyle != xvesStop:
    result.addAttrText("errorStyle", validationErrorStyleXml(v.errorStyle))
  result.addAttrText("promptTitle", v.promptTitle)
  result.addAttrText("prompt", v.prompt)
  result.addAttrText("errorTitle", v.errorTitle)
  result.addAttrText("error", v.error)
  result.add " sqref=\""
  var escaped = ""
  escaped.addEscapedText(v.sqref)
  result.add escaped
  result.add '"'
  var body = ""
  if v.formula1.len > 0:
    body.add "<formula1>"
    body.addEscapedText(qualifyFormula(v.formula1))
    body.add "</formula1>"
  if v.formula2.len > 0:
    body.add "<formula2>"
    body.addEscapedText(qualifyFormula(v.formula2))
    body.add "</formula2>"
  if body.len == 0:
    result.add "/>"
  else:
    result.add ">"
    result.add body
    result.add "</dataValidation>"

proc dataValidationsXml*(items: openArray[XlValidation]): string =
  ## `<dataValidations>` for `items`, or "" when empty.
  if items.len == 0: return ""
  result = "<dataValidations count=\"" & $items.len & "\">"
  for item in items:
    result.add dataValidationXml(item)
  result.add "</dataValidations>"

# ----------------------------------------------------------------------------
# Conditional formatting
# ----------------------------------------------------------------------------

type
  XlCfKind* = enum
    ## The `type` of a `<cfRule>` the editor can create.
    xcfkCellIs, xcfkExpression, xcfkColorScale, xcfkDataBar, xcfkIconSet,
    xcfkTop10, xcfkDuplicateValues, xcfkUniqueValues

  XlCfOp* = enum
    ## The `operator` of a cellIs/text rule.
    xcfoNone, xcfoBetween, xcfoNotBetween, xcfoEqual, xcfoNotEqual,
    xcfoGreaterThan, xcfoLessThan, xcfoGreaterThanOrEqual, xcfoLessThanOrEqual

  XlCfThresholdKind* = enum
    ## The `type` of a `<cfvo>` threshold.
    xcfvMin, xcfvMax, xcfvNum, xcfvPercent, xcfvPercentile, xcfvFormula

  XlCfThreshold* = object
    ## One `<cfvo>` threshold.
    kind*: XlCfThresholdKind
    value*: string
      ## The `val` attribute; empty for `min`/`max`.

  XlCfRuleSpec* = object
    ## A single `<cfRule>` the editor can serialize.
    kind*: XlCfKind
    operator*: XlCfOp
    priority*: int
      ## 1-based priority; 0 lets the writer assign one on emission.
    dxfId*: int
      ## Differential-format index, or -1 for none.
    text*: string
      ## Text for a text-comparison rule.
    stopIfTrue*: bool
    formulas*: seq[string]
      ## `<formula>` children (cellIs/expression).
    thresholds*: seq[XlCfThreshold]
      ## `<cfvo>` children (colorScale/dataBar/iconSet).
    colors*: seq[string]
      ## ARGB colors (colorScale stops, dataBar color, ...).
    iconSet*: string
      ## Icon-set name (`"3TrafficLights1"`, ...).
    showValue*: bool
      ## `showValue` for dataBar/iconSet (default true).
    reverse*: bool
      ## `reverse` for iconSet.

proc cfKindXml(k: XlCfKind): string =
  case k
  of xcfkCellIs: "cellIs"
  of xcfkExpression: "expression"
  of xcfkColorScale: "colorScale"
  of xcfkDataBar: "dataBar"
  of xcfkIconSet: "iconSet"
  of xcfkTop10: "top10"
  of xcfkDuplicateValues: "duplicateValues"
  of xcfkUniqueValues: "uniqueValues"

proc cfOpXml(o: XlCfOp): string =
  case o
  of xcfoNone: ""
  of xcfoBetween: "between"
  of xcfoNotBetween: "notBetween"
  of xcfoEqual: "equal"
  of xcfoNotEqual: "notEqual"
  of xcfoGreaterThan: "greaterThan"
  of xcfoLessThan: "lessThan"
  of xcfoGreaterThanOrEqual: "greaterThanOrEqual"
  of xcfoLessThanOrEqual: "lessThanOrEqual"

proc cfThresholdKindXml(k: XlCfThresholdKind): string =
  case k
  of xcfvMin: "min"
  of xcfvMax: "max"
  of xcfvNum: "num"
  of xcfvPercent: "percent"
  of xcfvPercentile: "percentile"
  of xcfvFormula: "formula"

proc cfvoXml(t: XlCfThreshold): string =
  result = "<cfvo type=\"" & cfThresholdKindXml(t.kind) & "\""
  if t.value.len > 0:
    result.add " val=\""
    result.addEscapedText(t.value)
    result.add '"'
  result.add "/>"

proc cfColorXml(argb: string): string =
  "<color rgb=\"" & argb & "\"/>"

proc cfRuleXml(r: XlCfRuleSpec): string =
  result = "<cfRule type=\"" & cfKindXml(r.kind) & "\""
  if r.dxfId >= 0:
    result.add " dxfId=\"" & $r.dxfId & "\""
  if r.priority > 0:
    result.add " priority=\"" & $r.priority & "\""
  if r.operator != xcfoNone:
    result.add " operator=\"" & cfOpXml(r.operator) & "\""
  if r.text.len > 0:
    result.add " text=\""
    result.addEscapedText(r.text)
    result.add '"'
  if r.stopIfTrue:
    result.add " stopIfTrue=\"1\""
  var body = ""
  for f in r.formulas:
    body.add "<formula>"
    body.addEscapedText(qualifyFormula(f))
    body.add "</formula>"
  case r.kind
  of xcfkColorScale:
    body.add "<colorScale>"
    for t in r.thresholds: body.add cfvoXml(t)
    for c in r.colors: body.add cfColorXml(c)
    body.add "</colorScale>"
  of xcfkDataBar:
    body.add "<dataBar"
    if not r.showValue: body.add " showValue=\"0\""
    body.add ">"
    for t in r.thresholds: body.add cfvoXml(t)
    if r.colors.len > 0: body.add cfColorXml(r.colors[0])
    body.add "</dataBar>"
  of xcfkIconSet:
    body.add "<iconSet"
    if r.iconSet.len > 0: body.add " iconSet=\"" & r.iconSet & "\""
    if not r.showValue: body.add " showValue=\"0\""
    if r.reverse: body.add " reverse=\"1\""
    body.add ">"
    for t in r.thresholds: body.add cfvoXml(t)
    body.add "</iconSet>"
  else: discard
  if body.len == 0:
    result.add "/>"
  else:
    result.add ">"
    result.add body
    result.add "</cfRule>"

proc conditionalFormattingXml*(sqref: string, rules: openArray[XlCfRuleSpec]): string =
  ## One `<conditionalFormatting>` block for `sqref` and `rules`, or "".
  if rules.len == 0: return ""
  result = "<conditionalFormatting sqref=\"" & sqref & "\">"
  for r in rules:
    result.add cfRuleXml(r)
  result.add "</conditionalFormatting>"

# ----------------------------------------------------------------------------
# Tables
# ----------------------------------------------------------------------------

type
  XlTableColumnSpec* = object
    ## One `<tableColumn>`.
    name*: string
    totalsRowFunction*: string
    totalsRowLabel*: string

  XlTableStyleSpec* = object
    ## A `<tableStyleInfo>`.
    name*: string
    showFirstColumn*, showLastColumn*, showRowStripes*, showColumnStripes*: bool

  XlTableSpec* = object
    ## A worksheet table, materialized as a `tableN.xml` part on save.
    name*: string
      ## The table name (also used as the display name).
    reference*: string
      ## The A1 range the table covers, header row included.
    columns*: seq[XlTableColumnSpec]
    styleInfo*: XlTableStyleSpec
    partName*: string
      ## Assigned when the part is written; empty until then.
    relationshipId*: string
      ## Assigned when the relationship is added.

proc tableXml*(spec: XlTableSpec, id: int): string =
  ## The `tableN.xml` content for `spec` with numeric `id`.
  result = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>" &
    "<table xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"" &
    " id=\"" & $id & "\" name=\"" & spec.name & "\" displayName=\"" &
    spec.name & "\" ref=\"" & spec.reference & "\" totalsRowShown=\"0\">" &
    "<autoFilter ref=\"" & spec.reference & "\"/>" &
    "<tableColumns count=\"" & $spec.columns.len & "\">"
  for i, col in spec.columns:
    result.add "<tableColumn id=\"" & $(i + 1) & "\" name=\"" & col.name & "\""
    if col.totalsRowFunction.len > 0:
      result.add " totalsRowFunction=\"" & col.totalsRowFunction & "\""
    if col.totalsRowLabel.len > 0:
      result.add " totalsRowLabel=\"" & col.totalsRowLabel & "\""
    result.add "/>"
  result.add "</tableColumns>"
  if spec.styleInfo.name.len > 0:
    let s = spec.styleInfo
    result.add "<tableStyleInfo name=\"" & s.name & "\" showFirstColumn=\"" &
      (if s.showFirstColumn: "1" else: "0") & "\" showLastColumn=\"" &
      (if s.showLastColumn: "1" else: "0") & "\" showRowStripes=\"" &
      (if s.showRowStripes: "1" else: "0") & "\" showColumnStripes=\"" &
      (if s.showColumnStripes: "1" else: "0") & "\"/>"
  result.add "</table>"

proc tablePartsXml*(specs: openArray[XlTableSpec]): string =
  ## `<tableParts>` fragment referencing the tables' relationship ids.
  if specs.len == 0: return ""
  result = "<tableParts count=\"" & $specs.len &
    "\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\">"
  for spec in specs:
    result.add "<tablePart r:id=\"" & spec.relationshipId & "\"/>"
  result.add "</tableParts>"
