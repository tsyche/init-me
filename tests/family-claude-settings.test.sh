#!/bin/bash
# The family baseline Claude Code settings.json: safe to ship (no personal
# paths, hooks or plugins), installed by setup-all.sh, and never overwrites a
# settings.json the machine's owner already has.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CFG="$ROOT/config/family-claude-settings.json"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

# Content: valid JSON with the protections on, nothing personal.
[[ -f "$CFG" ]] || fail "missing $CFG"
jq -e . "$CFG" >/dev/null || fail "invalid JSON"
jq -e '.sandbox.enabled == true' "$CFG" >/dev/null || fail "sandbox not enabled"
jq -e '.permissions.disableBypassPermissionsMode == "disable"' "$CFG" >/dev/null || fail "bypass mode allowed"
jq -e '.sandbox.filesystem.denyWrite | index("~/.claude/settings.json")' "$CFG" >/dev/null || fail "settings.json writable from Bash"
for rule in 'Read(~/.aws/**)' 'Read(~/.ssh/id_*)' 'Read(**/.env*)'; do
  jq -e --arg r "$rule" '.permissions.deny | index($r)' "$CFG" >/dev/null || fail "deny rule missing: $rule"
done
for rule in 'Bash(git push*)' 'Bash(sudo*)' 'Edit(~/.claude/settings.json)'; do
  jq -e --arg r "$rule" '.permissions.ask | index($r)' "$CFG" >/dev/null || fail "ask rule missing: $rule"
done
! grep -q '/Users/' "$CFG" || fail "personal path in config"
for key in hooks enabledPlugins extraKnownMarketplaces model statusLine skipDangerousModePermissionPrompt; do
  jq -e --arg k "$key" 'has($k) | not' "$CFG" >/dev/null || fail "personal key shipped: $key"
done

# shellcheck source=scripts/agentrc-light.sh
source "$ROOT/scripts/agentrc-light.sh"

# Installs when absent, private to the user.
dest="$T/home/.claude/settings.json"
_install_family_claude_settings "$CFG" "$dest" >/dev/null || fail "install returned non-zero"
cmp -s "$CFG" "$dest" || fail "not installed"
[[ "$(stat -c %a "$dest" 2>/dev/null || stat -f %Lp "$dest")" == 600 ]] || fail "mode not 600"

# Never overwrites an existing file or symlink.
echo '{"mine":true}' >"$dest"
_install_family_claude_settings "$CFG" "$dest" >/dev/null || fail "existing file not a clean skip"
[[ "$(cat "$dest")" == '{"mine":true}' ]] || fail "overwrote existing settings.json"
echo '{"linked":true}' >"$T/real.json"
rm "$dest"
ln -s "$T/real.json" "$dest"
_install_family_claude_settings "$CFG" "$dest" >/dev/null || fail "symlink not a clean skip"
[[ -L "$dest" && "$(cat "$T/real.json")" == '{"linked":true}' ]] || fail "replaced symlinked settings.json"

# setup-all.sh installs it on family machines (via _framework_setup, whose
# cases framework-offer.test.sh covers).
grep -q '_install_family_claude_settings ' "$ROOT/scripts/agentrc-light.sh" || fail "_framework_setup does not install it"
grep -q '_framework_setup ' "$ROOT/setup-all.sh" || fail "setup-all.sh does not install it"
echo "ok"
