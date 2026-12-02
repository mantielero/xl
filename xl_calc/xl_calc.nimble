#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

# Package
version       = "0.1.0"
author        = "Ward"
description   = "Formula evaluator for the xl library (separate package)"
license       = "MIT"
srcDir        = "src"
skipDirs      = @["tests"]

# Dependencies
requires "nim >= 2.0.16"
requires "xl >= 1.1.0"

# `xl` resolves from the installed Nimble package; `--path:../src` additionally
# resolves it from the sibling checkout when running inside the repository.
# `--path:src` exposes this package's own modules.
task test, "Run xl_calc unit tests":
  exec "nim c -r --mm:orc --path:../src --path:src tests/tvalues.nim"
  exec "nim c -r --mm:orc --path:../src --path:src tests/teval.nim"
  exec "nim c -r --mm:orc --path:../src --path:src tests/tdeps.nim"
