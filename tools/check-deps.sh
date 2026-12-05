#!/usr/bin/env bash
# Enforce the v2 architecture dependency rules (PLAN-V2, section 1).
#
# Rules:
#   1. core must not import book, stream or legacy.
#   2. book and stream import only core + infrastructure (opc, xmlio, zipio,
#      formula, offcrypto, cfb, ...) and not each other.
#   3. Nothing under src/ imports the removed legacy editor or private/xn.
#
# Exit status: 0 when the rules hold, 1 otherwise.

set -u
cd "$(dirname "$0")/.."

status=0

fail() {
  echo "check-deps: $*" >&2
  status=1
}

# No exceptions: the legacy editor and private/xn were removed in 2.0.0.
# Format: "path-prefix:import-substring"
exceptions=()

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
if [[ -d src/xlsx/core ]]; then
  while IFS= read -r file; do
    if grep -qE '^(import|export).*(book|stream|legacy)' "$file" 2>/dev/null; then
      fail "$file (core) imports book/stream/legacy"
    fi
  done < <(find src/xlsx/core -name '*.nim')
fi

# 3) book must not import stream, and stream must not import book.
if [[ -d src/xlsx/book ]]; then
  while IFS= read -r file; do
    if grep -qE '^(import|export).*stream' "$file" 2>/dev/null; then
      fail "$file (book) imports stream"
    fi
  done < <(find src/xlsx/book -name '*.nim')
fi
if [[ -d src/xlsx/stream ]]; then
  while IFS= read -r file; do
    if grep -qE '^(import|export).*book' "$file" 2>/dev/null; then
      fail "$file (stream) imports book"
    fi
  done < <(find src/xlsx/stream -name '*.nim')
fi

if [[ $status -eq 0 ]]; then
  echo "check-deps: OK"
fi
exit $status
