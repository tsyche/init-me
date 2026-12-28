#!/bin/bash
# init.sh must pass the family gh/glab answers on: bootstrap.sh installs both
# from the Brewfile unless WANT_GH / WANT_GLAB say no.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
fail() { echo "FAIL: $*" >&2; exit 1; }

# From the first question to the end of the machine-type branch, minus its "fi".
block="$(sed -n '/Set up gh (GitHub CLI)/,/^fi$/p' "$ROOT/init.sh" | sed '$d')"
[[ "$block" == *"Set up glab"* ]] || fail "gh/glab questions not found in init.sh"
sh="/bin/bash"; [[ -x "$sh" ]] || sh=bash
answers() { # GH GLAB — what a child process sees after these answers
  # shellcheck disable=SC2016  # expands in the child shell
  printf '%s\n' "$1" "$2" | env -u WANT_GH -u WANT_GLAB "$sh" -euo pipefail -c '
info() { :; }; brew() { :; }; gh() { :; }; glab() { :; }
'"$block"'
"$BASH" -c '\''echo "gh=${WANT_GH-unset} glab=${WANT_GLAB-unset}"'\'''
}
[[ "$(answers y n)" == "gh=y glab=n" ]] || fail "y, n gave: $(answers y n)"
[[ "$(answers "" "")" == "gh=n glab=n" ]] || fail "Enter must mean No, gave: $(answers "" "")"
echo "family cli answers: ok"
