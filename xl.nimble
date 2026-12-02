#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

# Package
version       = "1.1.0"
author        = "Ward"
description   = "Xl - Open XML Spreadsheet (Excel) Library for Nim"
license       = "MIT"
skipDirs      = @["examples", "docs", "xl_calc"]
srcDir        = "src"

# Dependencies
requires "nim >= 2.0.16"
requires "zippy >= 0.10.4"
requires "nimcrypto >= 0.6.0"

# Tests
task test, "Run unit and integration tests":
  exec "nim check --mm:orc src/xl.nim"
  exec "nim c -r --mm:orc tests/unit/txmlcmp.nim"
  exec "nim c -r --mm:orc tests/unit/txmlio.nim"
  exec "nim c -r --mm:orc tests/unit/tfastfloat.nim"
  exec "nim c -r --mm:orc tests/unit/tzipio.nim"
  exec "nim c -r --mm:orc tests/unit/tencrypted.nim"
  exec "nim c -r --mm:orc tests/unit/tprotection.nim"
  exec "nim c -r --mm:orc tests/unit/tzipdeflate.nim"
  exec "nim c -r --mm:orc --threads:on tests/unit/tzipdeflate.nim"
  exec "nim c -r --mm:orc tests/unit/topc.nim"
  exec "nim c -r --mm:orc tests/unit/tdirty.nim"
  exec "nim c -r --mm:orc tests/unit/tformatregistry.nim"
  exec "nim c -r --mm:orc tests/unit/tnumberformat.nim"
  exec "nim c -r --mm:orc tests/unit/tstreamingwriter.nim"
  exec "nim c -r --mm:orc tests/unit/tschemaorder.nim"
  exec "nim c -r --mm:orc tests/unit/texcellimits.nim"
  exec "nim c -r --mm:orc tests/unit/ttypemap.nim"
  exec "nim c -r --mm:orc tests/unit/tautofit.nim"
  exec "nim c -r --mm:orc tests/unit/tstyles.nim"
  exec "nim c -r --mm:orc tests/unit/tstylesformats.nim"
  exec "nim c -r --mm:orc tests/unit/trichtext.nim"
  exec "nim c -r --mm:orc tests/unit/twriterstyles.nim"
  exec "nim c -r --mm:orc tests/unit/tviews.nim"
  exec "nim c -r --mm:orc tests/unit/tautofilter.nim"
  exec "nim c -r --mm:orc tests/unit/thiddenoutline.nim"
  exec "nim c -r --mm:orc tests/unit/tpagesetup.nim"
  exec "nim c -r --mm:orc tests/unit/tprintareas.nim"
  exec "nim c -r --mm:orc tests/unit/tdataValidations.nim"
  exec "nim c -r --mm:orc tests/unit/tconditionalFormatting.nim"
  exec "nim c -r --mm:orc tests/unit/tdefinednames.nim"
  exec "nim c -r --mm:orc tests/unit/ttables.nim"
  exec "nim c -r --mm:orc tests/unit/tcomments.nim"
  exec "nim c -r --mm:orc tests/unit/timages.nim"
  exec "nim c -r --mm:orc tests/unit/timagedims.nim"
  exec "nim c -r --mm:orc tests/unit/tcharts.nim"
  exec "nim c -r --mm:orc tests/unit/tpreserve.nim"
  exec "nim c -r --mm:orc tests/unit/tdocprops.nim"
  exec "nim c -r --mm:orc tests/unit/tsparklines.nim"
  exec "nim c -r --mm:orc tests/unit/trefs.nim"
  exec "nim c -r --mm:orc tests/unit/trefrewrite.nim"
  exec "nim c -r --mm:orc tests/unit/trefdom.nim"
  exec "nim c -r --mm:orc tests/unit/tfuture.nim"
  exec "nim c -r --mm:orc tests/unit/tfuturewriter.nim"
  exec "nim c -r --mm:orc tests/unit/tarrayformula.nim"
  exec "nim c -r --mm:orc tests/unit/tdynamicarray.nim"
  exec "nim c -r --mm:orc tests/unit/tfullcalc.nim"
  exec "nim c -r --mm:orc tests/unit/tformulaparser.nim"
  exec "nim c -r --mm:orc tests/integration/tcli.nim"
  exec "nim c -r --mm:orc tests/integration/tformulacorpus.nim"
  exec "nim c -r --mm:orc tests/integration/tdifferential.nim"
  exec "nim c -r --mm:orc tests/integration/tdifferential_stream.nim"
  exec "nim c -r --mm:orc tests/integration/troundtrip.nim"
  exec "nim c -r --mm:orc tests/integration/tstream.nim"
  exec "nim c -r --mm:orc tests/integration/tparity.nim"
  exec "nim c -r --mm:orc tests/integration/tparallel.nim"
  exec "nim c -r --mm:orc --threads:on tests/integration/tparallel.nim"
  exec "nim c -r --mm:orc --threads:off tests/integration/tparallel.nim"
  exec "nim c -r --mm:orc tests/contract/tgolden.nim"
  exec "nim c -r --mm:orc tests/contract/tsrc.nim"
  exec "nim c -r --mm:orc tests/dates/tdates.nim"

task testCompat, "Run OS-compatibility smoke tests (macOS/Windows CI)":
  exec "nim check --mm:orc src/xl.nim"
  exec "nim c -r --mm:orc tests/unit/tzipio.nim"
  exec "nim c -r --mm:orc tests/unit/tencrypted.nim"
  exec "nim c -r --mm:orc tests/unit/tprotection.nim"
  exec "nim c -r --mm:orc tests/unit/tzipdeflate.nim"
  exec "nim c -r --mm:orc tests/unit/topc.nim"
  exec "nim c -r --mm:orc tests/unit/tdirty.nim"
  exec "nim c -r --mm:orc tests/unit/tstreamingwriter.nim"
  exec "nim c -r --mm:orc tests/unit/tschemaorder.nim"
  exec "nim c -r --mm:orc tests/integration/tcli.nim"
  exec "nim c -r --mm:orc tests/integration/troundtrip.nim"
  exec "nim c -r --mm:orc tests/integration/tstream.nim"
  exec "nim c -r --mm:orc tests/integration/tparallel.nim"
  exec "nim c -r --mm:orc tests/integration/tparity.nim"
  exec "nim c -r --mm:orc tests/contract/tgolden.nim"
  exec "nim c -r --mm:orc tests/contract/tsrc.nim"

# Examples
task example, "Build all the examples":
  withDir "examples":
    exec "nim r cell_referencing.nim"
    exec "nim r compat.nim"
    exec "nim r demo.nim"
    exec "nim r doc_properties.nim"
    exec "nim r hello_world.nim"
    exec "nim r hyperlink.nim"
    exec "nim r merge_rich_string.nim"
    exec "nim r protection.nim"
    exec "nim r skyscrapers.nim"
    exec "nim r styles.nim"
    exec "nim r template.nim"
    exec "nim r tutorial1.nim"
    exec "nim r tutorial2.nim"
    exec "nim r tutorial3.nim"

# Documentation
task docs, "Generate the HTML API documentation into docs/ (GitHub Pages root)":
  exec "nim doc --project --index:on --path:src --outdir:docs src/xl.nim"
  # GitHub Pages entry point and Jekyll opt-out (docgen clears the outdir).
  writeFile("docs/index.html", "<meta http-equiv=\"refresh\" content=\"0; url=xl.html\" />\n")
  writeFile("docs/.nojekyll", "")

# Sweep
task sweep, "Delete all xlsx files":
  exec "cmd /c IF EXIST examples\\*.xlsx del examples\\*.xlsx"
