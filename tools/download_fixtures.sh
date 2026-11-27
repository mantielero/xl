#!/usr/bin/env bash
# Download and sanitize the licensed XLSX fixture corpus.
# All URLs are pinned to the commits recorded in tests/fixtures/LICENSES.md.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

CALAMINE_COMMIT=93e2e6b32b87a7b1e80bd036ea63bbe6f1ca90a6
RUST_XLSXWRITER_COMMIT=e6dec73066a38d0a7ff8d12684ed0812156d639f
APACHE_POI_COMMIT=f63b77bb7497d950073969f9d418f2270dd87edd
CLOSEDXML_COMMIT=057f5976c788d97e8eac86d1a528bd5411d9386e
OPENPYXL_COMMIT=52c77fdee169dceefc11aceef956aa0367e9759a
LIBXLSXWRITER_COMMIT=282500e0b792d2f8d26d21e75c077ee9a102db60

if ! command -v curl >/dev/null 2>&1; then
  echo "curl is required" >&2
  exit 1
fi
if ! command -v python3 >/dev/null 2>&1; then
  echo "python3 is required" >&2
  exit 1
fi

if command -v sha256sum >/dev/null 2>&1; then
  checksum() { sha256sum "$1" | awk '{print $1}'; }
elif command -v shasum >/dev/null 2>&1; then
  checksum() { shasum -a 256 "$1" | awk '{print $1}'; }
else
  echo "sha256sum or shasum is required" >&2
  exit 1
fi

download() {
  local url="$1"
  local destination="$2"
  curl --fail --location --silent --show-error --retry 3 --retry-delay 1 \
    --output "$destination" "$url"
}

assert_checksum() {
  local expected="$1"
  local actual="$2"
  local label="$3"
  if [[ "$expected" != "$actual" ]]; then
    echo "checksum mismatch for $label: expected $expected, got $actual" >&2
    exit 1
  fi
}

source_url() {
  local source="$1"
  local source_path="$2"
  case "$source" in
    calamine)
      echo "https://raw.githubusercontent.com/tafia/calamine/$CALAMINE_COMMIT/$source_path"
      ;;
    rust_xlsxwriter)
      echo "https://raw.githubusercontent.com/jmcnamara/rust_xlsxwriter/$RUST_XLSXWRITER_COMMIT/$source_path"
      ;;
    apache_poi)
      echo "https://raw.githubusercontent.com/apache/poi/$APACHE_POI_COMMIT/$source_path"
      ;;
    closedxml)
      echo "https://raw.githubusercontent.com/ClosedXML/ClosedXML/$CLOSEDXML_COMMIT/$source_path"
      ;;
    openpyxl)
      echo "https://foss.heptapod.net/openpyxl/openpyxl/-/raw/$OPENPYXL_COMMIT/$source_path"
      ;;
    libxlsxwriter)
      echo "https://raw.githubusercontent.com/jmcnamara/libxlsxwriter/$LIBXLSXWRITER_COMMIT/$source_path"
      ;;
    *)
      echo "unknown fixture source: $source" >&2
      exit 1
      ;;
  esac
}

temporary_directory="$(mktemp -d)"
trap 'rm -rf "$temporary_directory"' EXIT

while IFS=$'\t' read -r destination source source_path upstream_sha fixture_sha cases; do
  [[ -z "$destination" ]] && continue
  url="$(source_url "$source" "$source_path")"
  echo "downloading $source/$source_path"
  download "$url" "$temporary_directory/upstream.xlsx"
  assert_checksum "$upstream_sha" "$(checksum "$temporary_directory/upstream.xlsx")" "$url"

  python3 tools/sanitize_fixture.py \
    "$temporary_directory/upstream.xlsx" "$temporary_directory/fixture.xlsx"
  assert_checksum "$fixture_sha" "$(checksum "$temporary_directory/fixture.xlsx")" "$destination"

  mkdir -p "$(dirname "$destination")"
  mv "$temporary_directory/fixture.xlsx" "$destination"
done < tests/fixtures/manifest.tsv

while IFS=$'\t' read -r destination sha url; do
  [[ -z "$destination" ]] && continue
  echo "downloading license $destination"
  download "$url" "$temporary_directory/license"
  assert_checksum "$sha" "$(checksum "$temporary_directory/license")" "$url"
  mkdir -p "$(dirname "$destination")"
  mv "$temporary_directory/license" "$destination"
done < tests/fixtures/licenses.tsv

while read -r expected path; do
  [[ -z "$expected" ]] && continue
  assert_checksum "$expected" "$(checksum "$path")" "$path"
done < tests/fixtures/SHA256SUMS

echo "fixture corpus verified"
