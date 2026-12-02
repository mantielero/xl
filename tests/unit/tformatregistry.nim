## Unit tests for the format registry and styles.xml serialization.

import std/[os, options, strutils]
import ../../src/xl
import ../../src/xl/zipwriter
import ../../tools/xmlcmp

proc requireContains(haystack, needle: string) =
  doAssert haystack.contains(needle), "missing: " & needle & "\n" & haystack

proc testDefaults() =
  var registry = newFormatRegistry()
  let xml = registry.serialize()
  requireContains(xml, XmlHeader)
  requireContains(xml, "<fonts count=\"1\"><font/></fonts>")
  requireContains(xml, "<fills count=\"2\"><fill><patternFill " &
    "patternType=\"none\"/></fill><fill><patternFill " &
    "patternType=\"none\"/></fill></fills>")
  requireContains(xml, "<borders count=\"1\"><border/></borders>")
  requireContains(xml, "<cellXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" " &
    "fillId=\"0\" borderId=\"0\" xfId=\"0\"/></cellXfs>")
  doAssert registry.formatCount() == 1
  doAssert registry.fontCount() == 1
  doAssert registry.fillCount() == 2
  doAssert registry.borderCount() == 1
  doAssert registry.numFmtCount() == 0
  doAssert builtinNumFmtCode(0) == "General"
  doAssert builtinNumFmtCode(2) == "0.00"
  doAssert builtinNumFmtCode(164) == ""
  doAssert sameXml(parseXmlString(xml), parseXmlString(xml))

proc testDedup() =
  var registry = newFormatRegistry()
  let style = XlStyle(font: XlFont(bold: some(true)))
  let id = registry.registerFormat(style)
  doAssert id == 1
  doAssert registry.registerFormat(style) == id
  doAssert registry.formatCount() == 2
  doAssert registry.fontCount() == 2
  let xml = registry.serialize()
  requireContains(xml, "<font><b/></font>")
  requireContains(xml, "<xf numFmtId=\"0\" fontId=\"1\" fillId=\"0\" " &
    "borderId=\"0\" xfId=\"0\" applyFont=\"1\"/>")
  # A failure here means the two registrations produced different xfs.
  doAssert xml.count("<xf ") == 2

proc testNumberFormats() =
  var registry = newFormatRegistry()
  doAssert registry.registerFormat(
    XlStyle(numFmt: XlNumFmt(code: some("0.00")))) == 1
  doAssert registry.numFmtCount() == 0
  doAssert registry.registerFormat(
    XlStyle(numFmt: XlNumFmt(code: some("yyyy-mm-dd")))) == 2
  doAssert registry.numFmtCount() == 1
  doAssert registry.registerFormat(
    XlStyle(numFmt: XlNumFmt(code: some("yyyy-mm-dd")))) == 2
  doAssert registry.registerFormat(
    XlStyle(numFmt: XlNumFmt(code: some("[h]:mm:ss")))) == 3
  doAssert registry.numFmtCount() == 1 # built-in id 46
  doAssert registry.registerFormat(
    XlStyle(numFmt: XlNumFmt(code: some("0.00;[Red]-0.00")))) == 4
  doAssert registry.numFmtCount() == 2
  let xml = registry.serialize()
  requireContains(xml, "<numFmts count=\"2\"><numFmt numFmtId=\"164\" " &
    "formatCode=\"yyyy-mm-dd\"/><numFmt numFmtId=\"165\" " &
    "formatCode=\"0.00;[Red]-0.00\"/></numFmts>")
  requireContains(xml, "numFmtId=\"164\" fontId=\"0\" fillId=\"0\" " &
    "borderId=\"0\" xfId=\"0\" applyNumberFormat=\"1\"")
  requireContains(xml, "numFmtId=\"2\" fontId=\"0\" fillId=\"0\" " &
    "borderId=\"0\" xfId=\"0\" applyNumberFormat=\"1\"")

proc testAllComponents() =
  var registry = newFormatRegistry()
  let style = XlStyle(
    font: XlFont(name: some("Calibri"), size: some(11.0), bold: some(true)),
    fill: XlFill(patternFill: some(XlPattern(
      patternType: some("solid"),
      fgColor: some(XlColor(rgb: some("FFFF0000")))))),
    border: XlBorder(bottom: some(XlSide(
      style: some("thin"), color: some(XlColor(theme: some(4)))))),
    alignment: XlAlignment(horizontal: some("center"),
                           wrapText: some(true), textRotation: some(-30)),
    protection: XlProtection(locked: some(false)))
  doAssert registry.registerFormat(style) == 1
  let xml = registry.serialize()
  requireContains(xml, "<font><name val=\"Calibri\"/><sz val=\"11.0\"/><b/></font>")
  requireContains(xml, "<patternFill patternType=\"solid\">" &
    "<fgColor rgb=\"FFFF0000\"/></patternFill>")
  requireContains(xml, "<bottom style=\"thin\"><color theme=\"4\"/></bottom>")
  requireContains(xml, "<alignment horizontal=\"center\" wrapText=\"1\" " &
    "textRotation=\"120\"/>")
  requireContains(xml, "<protection locked=\"0\"/>")
  requireContains(xml, "applyFont=\"1\" applyFill=\"1\" applyBorder=\"1\"" &
    " applyAlignment=\"1\" applyProtection=\"1\"")
  doAssert sameXml(parseXmlString(xml), parseXmlString(xml))

proc testEscaping() =
  var registry = newFormatRegistry()
  discard registry.registerFormat(XlStyle(
    numFmt: XlNumFmt(code: some("a&b<c>d\"e"))))
  requireContains(registry.serialize(),
    "formatCode=\"a&amp;b&lt;c&gt;d&quot;e\"")

proc testFlush() =
  var registry = newFormatRegistry()
  discard registry.registerFormat(XlStyle(font: XlFont(bold: some(true))))
  let path = getTempDir() / "xl-format-registry-flush.zip"
  let writer = openZipWriter(path)
  registry.flush(writer)
  writer.close()
  let archive = openZip(path)
  doAssert archive.hasEntry(StylesPart)
  doAssert archive.readEntry(StylesPart) == registry.serialize()
  archive.close()
  removeFile(path)

proc testMatchesLegacyDefaults() =
  var workbook = newWorkbook()
  discard workbook.add("Sheet1")
  let path = getTempDir() / "xl-format-registry-legacy.xlsx"
  workbook.save(path)
  let archive = openZip(path)
  let legacyXml = archive.readEntry("xl/styles.xml")
  archive.close()
  removeFile(path)
  # Legacy `createStyles` updates `fills@count` twice and leaves `borders`
  # without a count attribute. The new writer emits the valid attribute, so
  # normalize that single known legacy quirk before comparing documents.
  let normalizedLegacy = legacyXml.replace("<borders>",
    "<borders count=\"1\">")
  let expected = parseXmlString(normalizedLegacy)
  let actual = parseXmlString(newFormatRegistry().serialize())
  let differences = compareXml(expected, actual)
  doAssert differences.len == 0, differences.join("; ")

testDefaults()
testDedup()
testNumberFormats()
testAllComponents()
testEscaping()
testFlush()
testMatchesLegacyDefaults()
echo "tformatregistry: all format registry tests passed"
