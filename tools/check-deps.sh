#!/usr/bin/env bash
# Enforce the v2 architecture dependency rules (PLAN-V2, section 1).
#
# Rules:
#   1. core must not import book, stream or legacy.
#   2. book and stream import only core + infrastructure (opc, xmlio, zipio,
#      formula, offcrypto, cfb, ...) and not each other.
#   3. Nothing under src/ imports legacy or private/xn once the migration is
#      complete. Until then, the known exceptions are listed below.
#
# Exit status: 0 when the rules hold, 1 otherwise.

set -u
cd "$(dirname "$0")/.."

status=0

fail() {
  echo "check-deps: $*" >&2
  status=1
}

# Temporary exceptions (remove as phases progress; see PLAN-V2).
# Format: "path-prefix:import-substring"
exceptions=(
  "src/xl/styles.nim:legacy"
  "src/xl/typemap.nim:legacy"
  "src/xl/richtext.nim:legacy"
  "src/xl/writer/styles.nim:legacy"
  "src/xl/writer.nim:legacy"
  "src/xl.nim:legacy"
)

is_exception() {
  local file="$1" needle="$2" entry
  for entry in "${exceptions[@]}"; do
    if [[ "$file" == "${entry%%:*}" && "$needle" == *"${entry##*:}"* ]]; then
      return 0
    fi
  done
  return 1
}

# 1) src/ must not import legacy or private/xn, except listed exceptions.
while IFS= read -r file; do
  while IFS= read -r line; do
    case "$line" in
      import*legacy*|export*legacy*|import*xn*|export*xn*)
        if ! is_exception "$file" "$line"; then
          fail "$file imports legacy/xn: $line"
        fi
        ;;
    esac
  done < <(grep -nE '^(import|export)' "$file" 2>/dev/null)
done < <(find src -name '*.nim')

# 2) core must not import book/stream/legacy.
if [[ -d src/xl/core ]]; then
  while IFS= read -r file; do
    if grep -qE '^(import|export).*(book|stream|legacy)' "$file" 2>/dev/null; then
      fail "$file (core) imports book/stream/legacy"
    fi
  done < <(find src/xl/core -name '*.nim')
fi

# 3) book must not import stream, and stream must not import book.
if [[ -d src/xl/book ]]; then
  while IFS= read -r file; do
    if grep -qE '^(import|export).*stream' "$file" 2>/dev/null; then
      fail "$file (book) imports stream"
    fi
  done < <(find src/xl/book -name '*.nim')
fi
if [[ -d src/xl/stream ]]; then
  while IFS= read -r file; do
    if grep -qE '^(import|export).*book' "$file" 2>/dev/null; then
      fail "$file (stream) imports book"
    fi
  done < <(find src/xl/stream -name '*.nim')
fi

if [[ $status -eq 0 ]]; then
  echo "check-deps: OK"
fi
exit $status
