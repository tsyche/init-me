#!/bin/bash
# init.sh's macOS GitHub key: waits for a valid exported Secretive key and
# links only ~/.ssh/id_personal.pub to it, the layout dotfile-matrix expects.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

fn="$(sed -n '/^_secretive_github_key() {$/,/^}$/p' "$ROOT/init.sh")"
[[ -n "$fn" ]] || fail "_secretive_github_key not found in init.sh"
eval "$fn"

export HOME="$T/home"
pub="$HOME/.ssh/secretive/github-personal.pub"
ssh-keygen -q -t ecdsa -N '' -C test -f "$T/real" >/dev/null

# Missing key and no input: fails, no link.
_secretive_github_key </dev/null >/dev/null 2>&1 && fail "missing key should fail"
[[ ! -e "$HOME/.ssh/id_personal.pub" ]] || fail "link created for missing key"

# Invalid key file: still waits.
echo junk > "$pub"
_secretive_github_key </dev/null >/dev/null 2>&1 && fail "junk key should fail"

# Valid key: only the .pub is linked.
cp "$T/real.pub" "$pub"
_secretive_github_key </dev/null >/dev/null || fail "valid key failed"
[[ "$(readlink "$HOME/.ssh/id_personal.pub")" == "$pub" ]] || fail "wrong link target"
[[ ! -e "$HOME/.ssh/id_personal" ]] || fail "private key file created"

# The macOS branch uses it and skips the ssh-add step.
grep -q '_secretive_github_key$' "$ROOT/init.sh" || fail "init.sh never calls it"
# shellcheck disable=SC2016  # literal $OS
grep -qF 'if [[ "$OS" != "mac" ]]; then' "$ROOT/init.sh" || fail "ssh-add not skipped on macOS"
# Pinned, so an unattended `brew upgrade` can't replace the SSH agent.
grep -q 'brew pin --cask secretive' "$ROOT/init.sh" || fail "init.sh never pins Secretive"
echo "secretive-key: ok"
