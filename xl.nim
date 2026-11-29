#====================================================================
#
#         Xl - Open XML Spreadsheet (Excel) Library for Nim
#               Copyright (c) Chen Kai-Hung, Ward
#
#====================================================================

## Compatibility entry point for checkouts that compile from the repository
## root without Nimble's `src` path. Installed packages use `src/xl.nim`.

import src/xl/legacy
export legacy
import src/xl/reader
export reader
import src/xl/writer
export writer
import src/xl/typemap
export typemap
import src/xl/util/autofit
export autofit
import src/xl/richtext
export richtext
import src/xl/styles
export styles
import src/xl/features/imagedims
export imagedims
