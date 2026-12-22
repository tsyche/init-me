#!/bin/bash
# The PAT's git credential helper lives in the environment, never in
# ~/.gitconfig: on a re-run that file is a symlink to a read-only trusted copy,
# and `git config --global` killed init.sh there (VM test 2026-12-22). The
# helper must still drop macOS's system osxkeychain and serve the token.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'chmod -R u+w "$T"; rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

# Read-only global config, as links-install.sh leaves it.
mkdir -p "$T/trusted"
printf '[core]\n\tpager = cat\n' >"$T/trusted/gitconfig"
chmod 444 "$T/trusted/gitconfig"; chmod 555 "$T/trusted"
ln -s "$T/trusted/gitconfig" "$T/gitconfig"
before="$(cat "$T/gitconfig")"
# A system helper standing in for osxkeychain, which must never be asked.
# shellcheck disable=SC2016
printf '[credential]\n\thelper = "!f() { echo called >>%s/keychain.log; }; f"\n' "$T" >"$T/system"

for script in init.sh setup-all.sh; do
  fn="$(sed -n '/^use_token_credential_helper() {$/,/^}$/p' "$ROOT/$script")"
  [[ -n "$fn" ]] || fail "$script: no use_token_credential_helper"
  ! grep -qE 'git config --global (--add|--replace-all) credential\.helper' "$ROOT/$script" ||
    fail "$script still writes credential.helper to ~/.gitconfig"
  out="$(env -i PATH="$PATH" HOME="$T" GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_CONFIG_SYSTEM="$T/system" \
    GITHUB_TOKEN=tok123 bash -euc "$fn"'
use_token_credential_helper
printf "protocol=https\nhost=github.com\n\n" | git credential fill' 2>&1)" || fail "$script: $out"
  [[ "$out" == *"password=tok123"* ]] || fail "$script: token not served: $out"
  [[ ! -e "$T/keychain.log" ]] || fail "$script: system helper (osxkeychain) still consulted"
  [[ "$(cat "$T/gitconfig")" == "$before" ]] || fail "$script: global config changed"
done

# The purge clears the env helper too.
purge="$(sed -n '/^purge_github_credentials() {$/,/^}$/p' "$ROOT/setup-all.sh")"
[[ "$purge" == *"unset"*"GIT_CONFIG_COUNT"* ]] || fail "purge leaves the env helper set"
echo "token helper: ok"
