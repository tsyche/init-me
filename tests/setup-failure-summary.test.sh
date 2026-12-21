#!/bin/bash
# setup-all.sh must not end with "Setup complete!" after a step failed: the
# bootstrap failure scrolled past and the run looked clean (VM test 2026-12-21).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

{
  echo 'set -euo pipefail; info() { echo "$*"; }; warn() { echo "WARNING: $*"; }'
  sed -n '/^FAILED_STEPS=/p; /^run_step() {$/,/^}$/p; /^report_result() {$/,/^}$/p' "$ROOT/setup-all.sh"
  # shellcheck disable=SC2016
  echo 'run_step "demo step" "$1"; report_result'
} > "$T/run.sh"
grep -q '^report_result$' "$ROOT/setup-all.sh" || fail "setup-all.sh never calls report_result"

printf '#!/bin/sh\nexit 0\n' > "$T/ok"
printf '#!/bin/sh\nexit 1\n' > "$T/bad"
chmod +x "$T/ok" "$T/bad"
out="$(/bin/bash "$T/run.sh" "$T/ok")" || fail "clean run errored"
[[ "$out" == *"Setup complete!"* ]] || fail "clean run not reported complete: $out"
for path in "$T/bad" "$T/missing"; do
  out="$(/bin/bash "$T/run.sh" "$path")" || fail "failed run errored"
  [[ "$out" != *"Setup complete!"* ]] || fail "failure reported as complete"
  [[ "$out" == *"Setup INCOMPLETE"*"demo step"* ]] || fail "failed step not named: $out"
done
echo "setup failure summary: ok"
