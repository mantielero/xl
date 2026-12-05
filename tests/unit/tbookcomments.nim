## Unit tests for the v2 facade, phase 4 block 5b-2: comments and images.

import std/[base64, os, strutils]
import ../../src/xlsx/core/value
import ../../src/xlsx/book/bookapi
import ../../src/xlsx/zipio

proc tinyPng(): string =
  ## A minimal 16x16 red PNG (80 bytes).
  decode("iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAIAAACQkWgAAAAPUlEQVR4nGP8z4APMOGVHT4KAG2nAQFWgZ3BAAAAAElFTkSuQmCC")

block: # comments write a comments part, VML drawing and legacyDrawing
  let path = getTempDir() / "xl-cmt-basic.xlsx"
  var wb = newWorkbook()
  let ws = wb.active
  ws["A1"] = "hi"
  ws["A1"].addComment("First note", "Alice")
  ws["B2"] = "yo"
  ws["B2"].addComment("Second note")
  wb.save(path)
  wb.close()

  let z = openZip(path)
  try:
    doAssert z.hasEntry("xl/comments1.xml")
    doAssert z.hasEntry("xl/drawings/vmlDrawing1.vml")
    let comments = z.readEntry("xl/comments1.xml")
    doAssert "<author>Alice</author>" in comments
    doAssert "ref=\"A1\" authorId=\"0\"" in comments
    doAssert "ref=\"B2\" authorId=\"1\"" in comments
    doAssert "<t>First note</t>" in comments
    let vml = z.readEntry("xl/drawings/vmlDrawing1.vml")
    doAssert "ObjectType=\"Note\"" in vml
    let sheet = z.readEntry("xl/worksheets/sheet1.xml")
    doAssert "<legacyDrawing r:id=" in sheet
    let rels = z.readEntry("xl/worksheets/_rels/sheet1.xml.rels")
    doAssert "/relationships/comments" in rels
    doAssert "/relationships/vmlDrawing" in rels
    let types = z.readEntry("[Content_Types].xml")
    doAssert "spreadsheetml.comments+xml" in types
    doAssert "vmlDrawing" in types
  finally:
    z.close()
  removeFile(path)

block: # images write media, a drawing part and a drawing reference
  let path = getTempDir() / "xl-img-basic.xlsx"
  let png = tinyPng()
  var wb = newWorkbook()
  let ws = wb.active
  ws["A1"] = "pic"
  ws.addImage("A1", png, name = "logo")
  wb.save(path)
  wb.close()
  let z = openZip(path)
  try:
    doAssert z.hasEntry("xl/media/image1.png")
    doAssert z.hasEntry("xl/drawings/drawing1.xml")
    doAssert z.hasEntry("xl/drawings/_rels/drawing1.xml.rels")
    let drawing = z.readEntry("xl/drawings/drawing1.xml")
    doAssert "<xdr:oneCellAnchor>" in drawing
    doAssert "name=\"logo\"" in drawing
    # 16 px * 9525 EMU/px = 152400
    doAssert "cx=\"152400\" cy=\"152400\"" in drawing
    let rels = z.readEntry("xl/drawings/_rels/drawing1.xml.rels")
    doAssert "Target=\"../media/image1.png\"" in rels
    let sheet = z.readEntry("xl/worksheets/sheet1.xml")
    doAssert "<drawing r:id=" in sheet
  finally:
    z.close()
  removeFile(path)

block: # explicit EMU extents override the header
  let path = getTempDir() / "xl-img-extent.xlsx"
  var wb = newWorkbook()
  wb.active["A1"] = "x"
  wb.active.addImage("A1", tinyPng(), width = 300000'i64, height = 200000'i64)
  wb.save(path)
  wb.close()
  let z = openZip(path)
  try:
    doAssert "cx=\"300000\" cy=\"200000\"" in z.readEntry("xl/drawings/drawing1.xml")
  finally:
    z.close()
  removeFile(path)

echo "tbookcomments: ok"
