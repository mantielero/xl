## XML parity comparison utilities.
##
## The comparison is deliberately semantic enough for generated OOXML parts:
## attribute order, namespace declarations, prefix names, comments and
## formatting whitespace are ignored by default. Element order, attribute
## values and non-whitespace text are compared.
##
## runnableExamples:
##   let expected = parseXmlString("<row c=\"2\" r=\"1\"><c>v</c></row>")
##   let actual = parseXmlString("<row r=\"1\" c=\"2\">\n  <c> v </c>\n</row>")
##   doAssert sameXml(expected, actual)

import std/[algorithm, strformat, strtabs, strutils, unicode, xmlparser, xmltree]

type
  XmlCompareOptions* = object
    ## Controls how two XML documents are compared.
    ignorePrefixes*: bool
    ## Compare local names instead of qualified names.
    normalizeWhitespace*: bool
    ## Collapse runs of whitespace in text nodes.
    ignoreNamespaceDeclarations*: bool
    ## Skip `xmlns` and `xmlns:*` attributes.

  AttributePair = tuple[name, value: string]

proc defaultXmlCompareOptions*(): XmlCompareOptions =
  ## Returns the default options used by the parity harness.
  ##
  ## runnableExamples:
  ##   let options = defaultXmlCompareOptions()
  ##   doAssert options.ignorePrefixes
  ##   doAssert options.normalizeWhitespace
  ##   doAssert options.ignoreNamespaceDeclarations
  XmlCompareOptions(
    ignorePrefixes: true,
    normalizeWhitespace: true,
    ignoreNamespaceDeclarations: true
  )

proc localName(name: string, options: XmlCompareOptions): string =
  ## Returns the local part of a qualified XML name when prefixes are ignored.
  if options.ignorePrefixes:
    let separator = name.rfind(':')
    if separator >= 0:
      result = name[separator + 1 .. ^1]
    else:
      result = name
  else:
    result = name

proc isNamespaceDeclaration(name: string): bool =
  ## Returns true for `xmlns` and prefixed namespace declarations.
  name == "xmlns" or name.startsWith("xmlns:")

proc decodeEntity(name: string): string =
  ## Decodes the five predefined entities and numeric character references.
  ## Unknown entity references are kept verbatim.
  case name
  of "amp": return "&"
  of "lt": return "<"
  of "gt": return ">"
  of "quot": return "\""
  of "apos": return "'"
  else: discard

  if name.len > 1 and name[0] == '#':
    var codepoint = 0
    var valid = true
    if name.len > 2 and name[1] in {'x', 'X'}:
      for digit in name[2 .. ^1]:
        let value =
          case digit
          of '0' .. '9': ord(digit) - ord('0')
          of 'a' .. 'f': ord(digit) - ord('a') + 10
          of 'A' .. 'F': ord(digit) - ord('A') + 10
          else: -1
        if value < 0:
          valid = false
          break
        codepoint = codepoint * 16 + value
    else:
      for digit in name[1 .. ^1]:
        if digit notin {'0' .. '9'}:
          valid = false
          break
        codepoint = codepoint * 10 + (ord(digit) - ord('0'))

    if valid and codepoint > 0 and codepoint <= 0x10ffff and
        not (codepoint >= 0xd800 and codepoint <= 0xdfff):
      return toUTF8(Rune(int32(codepoint)))

  result = "&" & name & ";"

proc isTextNode(node: XmlNode): bool =
  ## Returns true for nodes that contribute character data.
  node.kind in {xnText, xnVerbatimText, xnCData, xnEntity}

proc textValue(node: XmlNode): string =
  ## Returns decoded character data for a text-like node.
  case node.kind
  of xnEntity: decodeEntity(node.text)
  else: node.text

proc normalizeWhitespace(value: string): string =
  ## Collapsess whitespace runs into single spaces and trims the ends.
  result = newStringOfCap(value.len)
  var pendingSpace = false
  for character in value:
    if character in {' ', '\t', '\r', '\n'}:
      pendingSpace = result.len > 0
    else:
      if pendingSpace:
        result.add ' '
        pendingSpace = false
      result.add character

proc flushText(buffer: var string, result: var seq[XmlNode],
               options: XmlCompareOptions) =
  ## Appends buffered character data as one synthetic text node.
  if buffer.len == 0:
    return
  if options.normalizeWhitespace:
    result.add newText(normalizeWhitespace(buffer))
  else:
    result.add newText(buffer)
  buffer.setLen(0)

proc significantChildren(node: XmlNode, options: XmlCompareOptions): seq[XmlNode] =
  ## Returns children in document order with comments and formatting removed.
  if node.kind != xnElement:
    return

  var buffer = ""
  for child in node:
    if isTextNode(child):
      buffer.add textValue(child)
    elif child.kind != xnComment:
      flushText(buffer, result, options)
      result.add child
  flushText(buffer, result, options)

proc attributePairs(node: XmlNode, options: XmlCompareOptions): seq[AttributePair] =
  ## Returns attributes sorted by local name and value.
  let attributes = node.attrs
  if attributes != nil:
    for key, value in attributes:
      if options.ignoreNamespaceDeclarations and isNamespaceDeclaration(key):
        continue
      result.add (localName(key, options), value)

  result.sort(
    proc(a, b: AttributePair): int =
      result = cmp(a.name, b.name)
      if result == 0:
        result = cmp(a.value, b.value)
  )

proc formatAttributes(pairs: seq[AttributePair]): string =
  ## Renders attribute pairs for diagnostic messages.
  for pair in pairs:
    result.add " " & pair.name & "=\"" & pair.value & "\""

proc childLabel(children: seq[XmlNode], index: int,
                options: XmlCompareOptions): string =
  ## Returns a stable path component for a child node.
  let node = children[index]
  if node.kind == xnElement:
    let name = localName(node.tag, options)
    var ordinal = 0
    for i in 0 .. index:
      if children[i].kind == xnElement and
          localName(children[i].tag, options) == name:
        inc ordinal
    result = name & "[" & $ordinal & "]"
  else:
    var ordinal = 0
    for i in 0 .. index:
      if children[i].kind != xnElement:
        inc ordinal
    result = "text()[" & $ordinal & "]"

proc appendPath(path, label: string): string =
  ## Appends a label to a comparison path.
  if path.len == 0 or path == "/":
    "/" & label
  else:
    path & "/" & label

proc compareNodes(expected, actual: XmlNode, path: string,
                  options: XmlCompareOptions): seq[string] =
  ## Recursively compares two nodes and collects human-readable differences.
  if expected.kind != actual.kind:
    result.add &"{path}: node kind differs: {expected.kind} != {actual.kind}"
    return

  case expected.kind
  of xnElement:
    let expectedTag = localName(expected.tag, options)
    let actualTag = localName(actual.tag, options)
    if expectedTag != actualTag:
      result.add &"{path}: element differs: {expectedTag} != {actualTag}"

    let expectedAttributes = attributePairs(expected, options)
    let actualAttributes = attributePairs(actual, options)
    if expectedAttributes != actualAttributes:
      result.add &"{path}: attributes differ: " &
        formatAttributes(expectedAttributes) & " != " &
        formatAttributes(actualAttributes)

    let expectedChildren = significantChildren(expected, options)
    let actualChildren = significantChildren(actual, options)
    if expectedChildren.len != actualChildren.len:
      result.add &"{path}: child count differs: " &
        $expectedChildren.len & " != " & $actualChildren.len

    for index in 0 ..< min(expectedChildren.len, actualChildren.len):
      let label = childLabel(expectedChildren, index, options)
      result.add compareNodes(
        expectedChildren[index],
        actualChildren[index],
        appendPath(path, label),
        options
      )
  of xnText, xnVerbatimText, xnCData, xnEntity:
    let expectedText =
      if options.normalizeWhitespace: normalizeWhitespace(textValue(expected))
      else: textValue(expected)
    let actualText =
      if options.normalizeWhitespace: normalizeWhitespace(textValue(actual))
      else: textValue(actual)
    if expectedText != actualText:
      result.add &"{path}: text differs: \"{expectedText}\" != \"{actualText}\""
  of xnComment:
    discard

proc parseXmlString*(xml: string): XmlNode =
  ## Parses an XML document from a string, ignoring comments and formatting.
  ##
  ## runnableExamples:
  ##   let node = parseXmlString("<a><b>v</b></a>")
  ##   doAssert node.tag == "a"
  parseXml(xml, {})

proc parseXmlFile*(path: string): XmlNode =
  ## Parses an XML document from a file, ignoring comments and formatting.
  ##
  ## runnableExamples:
  ##   discard "See parseXmlString for a string-based example."
  loadXml(path, {})

proc compareXml*(expected, actual: XmlNode,
                 options = defaultXmlCompareOptions()): seq[string] =
  ## Compares two parsed documents and returns all differences found.
  ## An empty result means that the documents are equivalent.
  ##
  ## runnableExamples:
  ##   let a = parseXmlString("<a b=\"1\" />")
  ##   let b = parseXmlString("<a b=\"1\"></a>")
  ##   doAssert compareXml(a, b).len == 0
  if expected.isNil or actual.isNil:
    result.add "one or both XML documents are nil"
    return
  result = compareNodes(expected, actual, "/", options)

proc sameXml*(expected, actual: XmlNode,
              options = defaultXmlCompareOptions()): bool =
  ## Returns true when two parsed documents are equivalent.
  ##
  ## runnableExamples:
  ##   doAssert sameXml(parseXmlString("<a />"), parseXmlString("<a />"))
  compareXml(expected, actual, options).len == 0

proc compareXmlFiles*(expectedPath, actualPath: string,
                      options = defaultXmlCompareOptions()): seq[string] =
  ## Parses and compares two XML files.
  ##
  ## runnableExamples:
  ##   discard "Use two XML files with compareXmlFilePaths in the CLI."
  compareXml(parseXmlFile(expectedPath), parseXmlFile(actualPath), options)

when isMainModule:
  import std/cmdline

  const usage = """Usage: xmlcmp [options] EXPECTED.xml ACTUAL.xml

Options:
  --exact-text                  Do not collapse whitespace in text nodes
  --keep-prefixes               Compare qualified tag and attribute names
  --keep-namespace-declarations Compare xmlns attributes

Exit status is 0 when the documents are equivalent and 1 otherwise."""

  var
    options = defaultXmlCompareOptions()
    paths: seq[string]

  for argument in commandLineParams():
    case argument
    of "--help", "-h":
      echo usage
      quit(0)
    of "--exact-text":
      options.normalizeWhitespace = false
    of "--keep-prefixes":
      options.ignorePrefixes = false
    of "--keep-namespace-declarations":
      options.ignoreNamespaceDeclarations = false
    else:
      if argument.startsWith("-"):
        echo "unknown option: " & argument
        echo usage
        quit(2)
      paths.add argument

  if paths.len != 2:
    echo usage
    quit(2)

  let differences = compareXmlFiles(paths[0], paths[1], options)
  for difference in differences:
    echo difference
  if differences.len > 0:
    quit(1)
  echo "XML documents are equivalent"
