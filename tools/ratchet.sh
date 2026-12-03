#!/usr/bin/env bash
# Guard against losing test coverage during the v2 migration (PLAN-V2, 5.3).
#
# Counts test files and `doAssert` occurrences and compares them with the
# baseline stored in tests/.ratchet. If the baseline file does not exist it is
# created from the current tree. Run with --update to raise the baseline.
#
# Exit status: 0 when the counts are >= the baseline, 1 otherwise.

set -u
cd "$(dirname "$0")/.."

baseline_file="tests/.ratchet"
update=0
[[ "${1:-}" == "--update" ]] && update=1

files=$(find tests -name '*.nim' | wc -l | tr -d ' ')
asserts=$(grep -rh "doAssert" tests --include='*.nim' 2>/dev/null | wc -l | tr -d ' ')

if [[ ! -f "$baseline_file" || $update -eq 1 ]]; then
  printf 'files=%s\nasserts=%s\n' "$files" "$asserts" > "$baseline_file"
  echo "ratchet: baseline set to files=$files asserts=$asserts"
  exit 0
fi

base_files=$(sed -n 's/^files=//p' "$baseline_file")
base_asserts=$(sed -n 's/^asserts=//p' "$baseline_file")

status=0
if (( files < base_files )); then
  echo "ratchet: test files dropped from $base_files to $files" >&2
  status=1
fi
if (( asserts < base_asserts )); then
  echo "ratchet: doAssert count dropped from $base_asserts to $asserts" >&2
  status=1
fi

if [[ $status -eq 0 ]]; then
  echo "ratchet: OK (files=$files asserts=$asserts)"
fi
exit $status
