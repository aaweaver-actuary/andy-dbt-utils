#!/usr/bin/env bash
set -euo pipefail

SPEC_PATH="${1:-lookup-models.yml}"
OUT_DIR="${2:-models/lookups}"
EMIT_TESTS="${3:-true}"
FORCE="${4:-false}"

mkdir -p "$OUT_DIR"

OUTPUT="$(dbt run-operation render_lookup_files --args "{\"spec_path\":\"$SPEC_PATH\",\"output_dir\":\"$OUT_DIR\",\"emit_tests\":$EMIT_TESTS}")"

current=""
buf=""

write_file () {
  local p="$1"
  local c="$2"
  mkdir -p "$(dirname "$p")"
  if [[ -f "$p" && "$FORCE" != "true" ]]; then
    echo "SKIP $p"
    return
  fi
  printf "%s" "$c" > "$p"
  echo "WROTE $p"
}

while IFS= read -r line; do
  if [[ "$line" == "###FILE_BEGIN "* ]]; then
    current="${line#'###FILE_BEGIN '}"
    buf=""
  elif [[ "$line" == "###FILE_END "* ]]; then
    write_file "$current" "$buf"
    current=""
  elif [[ -n "$current" ]]; then
    buf+="$line"$'\n'
  fi
done <<< "$OUTPUT"