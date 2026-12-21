#!/bin/bash
# scripts/run-tests.sh must fail when an earlier test fails and a later one
# passes, and must still run every test.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

printf 'exit 1\n' >"$T/a-fails.test.sh"
printf 'touch "%s/ran-b"\n' "$T" >"$T/b-passes.test.sh"

if bash "$ROOT/scripts/run-tests.sh" "$T" 2>"$T/err"; then
  fail "run-tests.sh exited 0 although a-fails.test.sh failed"
fi
[ -e "$T/ran-b" ] || fail "run-tests.sh stopped before running b-passes.test.sh"
grep -q 'a-fails.test.sh' "$T/err" || fail "failed test not named in output"

rm "$T/a-fails.test.sh" "$T/ran-b"
bash "$ROOT/scripts/run-tests.sh" "$T" || fail "run-tests.sh failed with only passing tests"

echo "PASS: run-tests"
