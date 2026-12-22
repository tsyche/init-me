#!/bin/bash
# init.sh's existing-key lookup must survive no match under /bin/bash: bash 3.2
# (macOS) treats an empty "${arr[@]}" as unbound under set -u, which killed a
# fresh personal setup right after the gh login (VM test 2026-12-22).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

block="$(sed -n '/^_bootstrap_key_host=/,/^done$/p' "$ROOT/init.sh")"
[[ "$block" == *_existing_bootstrap_key* ]] || fail "key lookup block not found in init.sh"
sh="/bin/bash"; [[ -x "$sh" ]] || sh=bash
# shellcheck disable=SC2016  # expands in the child shell
lookup() { HOME="$T" "$sh" -euo pipefail -c "$block"'
echo "found=$_existing_bootstrap_key"' 2>&1; }

mkdir -p "$T/.ssh"
out="$(lookup)" || fail "no key yet: $out"
[[ "$out" == "found=" ]] || fail "no key yet: $out"

host="$(hostname -s 2>/dev/null || hostname)"
touch "$T/.ssh/id_${host}_20261222" "$T/.ssh/id_${host}_20261222.pub"
out="$(lookup)" || fail "key present: $out"
[[ "$out" == "found=$T/.ssh/id_${host}_20261222" ]] || fail "key present: $out"
echo "bootstrap key lookup: ok"
