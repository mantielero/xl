## Unit tests for the XML parity harness.
import std/[os, syncio]
import ../../tools/xmlcmp

block:
  # Attribute order, indentation and text whitespace are ignored.
  let expected = parseXmlString("""<root b="2" a="1"><child>text</child></root>""")
  let actual = parseXmlString("""<root a="1" b="2">
  <child>  text  </child>
</root>""")
  doAssert sameXml(expected, actual)

block:
  # Prefixes, namespace declarations and a UTF-8 BOM are ignored by default.
  let expected = parseXmlString(
    "\xEF\xBB\xBF<x:root xmlns:x=\"urn:test\"><x:child>v</x:child></x:root>")
  let actual = parseXmlString(
    "<root xmlns=\"urn:test\"><child>v</child></root>")
  doAssert sameXml(expected, actual)

  var options = defaultXmlCompareOptions()
  options.ignorePrefixes = false
  doAssert not sameXml(expected, actual, options)

block:
  # Predefined and numeric entities decode to the same character data.
  let named = parseXmlString("<t>A &amp; B</t>")
  let numeric = parseXmlString("<t>A &#38; B</t>")
  let cdata = parseXmlString("<t><![CDATA[A & B]]></t>")
  doAssert sameXml(named, numeric)
  doAssert sameXml(named, cdata)

block:
  # Element order and attribute values are significant.
  let ordered = parseXmlString("<r><a /><b /></r>")
  let reversed = parseXmlString("<r><b /><a /></r>")
  doAssert compareXml(ordered, reversed).len > 0

  let one = parseXmlString("<c r=\"A1\" />")
  let two = parseXmlString("<c r=\"A2\" />")
  doAssert compareXml(one, two).len > 0

block:
  # Whitespace collapsing can be disabled.
  let collapsed = parseXmlString("<t>a b</t>")
  let spaced = parseXmlString("<t>a   b</t>")
  doAssert sameXml(collapsed, spaced)

  var options = defaultXmlCompareOptions()
  options.normalizeWhitespace = false
  doAssert not sameXml(collapsed, spaced, options)

block:
  # Comments are not part of the parity comparison.
  let withComment = parseXmlString("<r><!-- ignored --><a /></r>")
  let withoutComment = parseXmlString("<r><a /></r>")
  doAssert sameXml(withComment, withoutComment)

block:
  # The file API behaves like the string API.
  let firstPath = getTempDir() / "xl_xmlcmp_first.xml"
  let secondPath = getTempDir() / "xl_xmlcmp_second.xml"
  writeFile(firstPath, "<r b=\"2\" a=\"1\"><v>1</v></r>")
  writeFile(secondPath, "<r a=\"1\" b=\"2\">\n  <v> 1 </v>\n</r>")
  doAssert compareXmlFiles(firstPath, secondPath).len == 0
  removeFile(firstPath)
  removeFile(secondPath)

echo "txmlcmp: all tests passed"
