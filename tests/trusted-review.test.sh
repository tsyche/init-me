#!/bin/bash
# setup-all.sh ends by reviewing the trusted copies on framework machines: the
# framework install leaves hook scripts stale, and a hint scrolled past unseen
# (VM test 2026-12-21). y applies the shown token; anything else leaves the
# exact command to run as the very last line.
set -euo pipefail
# Under /bin/bash, as setup-all.sh runs: on macOS that is bash 3.2, whose ERR
# trap fires in command substitutions where bash 5's does not.
[[ -n "${TRUSTED_REVIEW_REEXEC:-}" || ! -x /bin/bash ]] || TRUSTED_REVIEW_REEXEC=1 exec /bin/bash "$0" "$@"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
out=""
fail() { echo "FAIL: $*"$'\n'"$out" >&2; exit 1; }
info() { echo "$*"; }
warn() { echo "WARNING: $*"; }

# shellcheck source=scripts/agentrc-light.sh
source "$ROOT/scripts/agentrc-light.sh"

# home NAME STATE: framework installed; stub trusted-install.sh in STATE
# (stale | current | applyfail) that logs its arguments.
home() {
  H="$T/$1"
  mkdir -p "$H/.agentrc" "$H/.local/libexec/agent-trusted"
  touch "$H/.agentrc/.framework-installed"
  TI="$H/.local/libexec/agent-trusted/trusted-install.sh"
  cat >"$TI" <<STUB
#!/bin/bash
echo "\$*" >>"$H/ti.log"
case "$2:\${1:-}" in
  current:*) echo "all up to date"; exit 0 ;;
  stale:--apply) echo "installed x"; exit 0 ;;
  applyfail:--apply) exit 1 ;;
esac
echo "--- installed/x"
echo "  $TI --apply 0123456789ab"
exit 1
STUB
  chmod +x "$TI"
}
review() { # ANSWER [MACHINE_TYPE] — under setup-all.sh's errtrace + ERR trap,
  # which also fires in command substitutions: a stale review (exit 1) printed
  # "ERROR: died" there though the run went on (VM test 2026-12-22).
  out="$(set -E; trap 'echo "TRAP: died running $BASH_COMMAND"' ERR
    HOME="$H" MACHINE_TYPE="${2:-family}" _trusted_review 2>&1 <<<"$1")" || fail "review errored"
  [[ "$out" != *"TRAP: died"* ]] || fail "ERR trap fired"
}
last() { printf '%s\n' "$out" | tail -1; }

home yes stale; review y
[[ "$(cat "$H/ti.log")" == $'\n--apply 0123456789ab' ]] || fail "y: wrong calls: $(cat "$H/ti.log")"
[[ "$out" == *"--- installed/x"* ]] || fail "y: diff not shown"
[[ "$(last)" != *"later"* ]] || fail "y: reminder printed after a good apply"

for a in n ""; do
  home "no-$a" stale; review "$a"
  [[ "$(cat "$H/ti.log")" == "" ]] || fail "'$a': applied without a yes"
  [[ "$(last)" == "Review and install later: $TI" ]] || fail "'$a': last line: $(last)"
done

home applyfail applyfail; review y
[[ "$(last)" == "Review and install later: $TI" ]] || fail "failed apply: last line: $(last)"

home current current; review y
[[ "$(cat "$H/ti.log")" == "" ]] || fail "current: asked or applied"

home personal stale; review y personal
[[ -z "$out" && ! -e "$H/ti.log" ]] || fail "personal machine reviewed"
home nofw stale; rm "$H/.agentrc/.framework-installed"; review y
[[ -z "$out" && ! -e "$H/ti.log" ]] || fail "reviewed without a framework install"

# Wiring: the review is setup-all's last statement, and the installer's own hint
# is silenced during setup so it is not shown twice.
[[ "$(grep -v '^\s*\(#\|$\)' "$ROOT/setup-all.sh" | tail -1)" == "_trusted_review" ]] ||
  fail "setup-all.sh does not end with _trusted_review"
grep -q 'FRAMEWORK_SKIP_TRUSTED=1 .*framework-install.sh' "$ROOT/scripts/agentrc-light.sh" ||
  fail "_framework_setup does not silence the installer's trusted hint"
echo "trusted review: ok"
