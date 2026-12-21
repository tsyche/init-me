#!/bin/bash
# Run every *.test.sh in DIR (default: tests/) and exit non-zero if any
# failed. A plain `for` loop returns only the last test's status, which
# hid earlier failures under `just test`; CI and just both call this.
set -uo pipefail

dir="${1:-tests}"
failed=()
for t in "$dir"/*.test.sh; do
  [ -e "$t" ] || continue
  bash "$t" || failed+=("$t")
done
if [ "${#failed[@]}" -gt 0 ]; then
  printf 'FAILED: %s\n' "${failed[@]}" >&2
  exit 1
fi
