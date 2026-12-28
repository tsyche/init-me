#!/bin/bash
# setup-all.sh offers the agent framework to family AND employer machines: asked
# once up front, installed at Step 4 (after bootstrap.sh, which brings jq).
# A family machine without the framework still gets the baseline settings.json.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

# shellcheck source=scripts/agentrc-light.sh
source "$ROOT/scripts/agentrc-light.sh"

# Stub root: the real baseline config, an installer that logs and can fail.
S="$T/root"
mkdir -p "$S/config" "$S/scripts"
cp "$ROOT/config/family-claude-settings.json" "$S/config/"
cat >"$S/scripts/framework-install.sh" <<'STUB'
#!/bin/bash
echo "$MACHINE_TYPE" >>"$HOME/installer.log"
[[ -z "${STUB_FAIL:-}" ]] || exit 1
mkdir -p "$HOME/.agentrc" && touch "$HOME/.agentrc/.framework-installed"
STUB
chmod +x "$S/scripts/framework-install.sh"

fresh() { # fresh home, no answer yet
  export HOME="$T/home-$1"
  mkdir -p "$HOME"
  unset AGENTRC_FRAMEWORK STUB_FAIL
}

# Ask: Enter or y means yes, n means no, and no terminal input at all means no
# (the install needs a person to add its key); a preset answer or an installed
# framework is never asked about.
fresh ask-y
_framework_ask <<<"y" >/dev/null 2>&1
[[ "$AGENTRC_FRAMEWORK" == yes ]] || fail "y not taken as yes"
fresh ask-n
_framework_ask <<<"n" >/dev/null 2>&1
[[ "$AGENTRC_FRAMEWORK" == no ]] || fail "n not taken as no"
fresh ask-enter
_framework_ask <<<"" >/dev/null 2>&1
[[ "$AGENTRC_FRAMEWORK" == yes ]] || fail "Enter not taken as yes"
fresh ask-eof
_framework_ask </dev/null >/dev/null 2>&1
[[ "$AGENTRC_FRAMEWORK" == no ]] || fail "no input not taken as no"
fresh preset
export AGENTRC_FRAMEWORK=no
_framework_ask <<<"y" >/dev/null 2>&1
[[ "$AGENTRC_FRAMEWORK" == no ]] || fail "asked again despite a preset answer"
fresh installed
mkdir -p "$HOME/.agentrc" && touch "$HOME/.agentrc/.framework-installed"
_framework_ask </dev/null >/dev/null 2>&1
[[ "$AGENTRC_FRAMEWORK" == yes ]] || fail "installed framework not counted as yes"

# Employer, yes: the installer runs as employer; no family baseline.
fresh emp-yes
AGENTRC_FRAMEWORK=yes MACHINE_TYPE=employer _framework_setup "$S" >/dev/null 2>&1 || fail "employer install failed"
[[ "$(cat "$HOME/installer.log")" == employer ]] || fail "installer not run as employer"
[[ ! -e "$HOME/.claude/settings.json" ]] || fail "family baseline put on an employer machine"

# Employer, no: nothing at all.
fresh emp-no
AGENTRC_FRAMEWORK=no MACHINE_TYPE=employer _framework_setup "$S" >/dev/null 2>&1 || fail "employer decline returned non-zero"
[[ ! -e "$HOME/installer.log" && ! -e "$HOME/.claude/settings.json" ]] || fail "employer decline changed something"

# Family, no: baseline settings only.
fresh fam-no
AGENTRC_FRAMEWORK=no MACHINE_TYPE=family _framework_setup "$S" >/dev/null 2>&1 || fail "family decline returned non-zero"
[[ ! -e "$HOME/installer.log" ]] || fail "installer ran after a no"
cmp -s "$S/config/family-claude-settings.json" "$HOME/.claude/settings.json" || fail "family baseline missing after a no"

# Family, yes: the framework builds settings.json, so no baseline.
fresh fam-yes
AGENTRC_FRAMEWORK=yes MACHINE_TYPE=family _framework_setup "$S" >/dev/null 2>&1 || fail "family install failed"
[[ "$(cat "$HOME/installer.log")" == family ]] || fail "installer not run as family"
[[ ! -e "$HOME/.claude/settings.json" ]] || fail "baseline installed alongside the framework"

# Family, yes but the install fails: reported, and the baseline still lands.
fresh fam-fail
rc=0
STUB_FAIL=1 AGENTRC_FRAMEWORK=yes MACHINE_TYPE=family _framework_setup "$S" >/dev/null 2>&1 || rc=$?
[[ "$rc" != 0 ]] || fail "failed install not reported"
[[ -f "$HOME/.claude/settings.json" ]] || fail "no baseline after a failed install"

# Wiring: setup-all.sh asks before bootstrap and installs after it; init.sh
# no longer skips employers or copies skills itself.
ask="$(grep -n '_framework_ask' "$ROOT/setup-all.sh" | head -1 | cut -d: -f1 || true)"
boot="$(grep -n 'run_step "dotfile-matrix bootstrap"' "$ROOT/setup-all.sh" | cut -d: -f1 || true)"
setup="$(grep -n '_framework_setup ' "$ROOT/setup-all.sh" | head -1 | cut -d: -f1 || true)"
[[ -n "$ask" && -n "$boot" && -n "$setup" ]] || fail "setup-all.sh does not ask and install"
((ask < boot && boot < setup)) || fail "setup-all.sh order: ask, bootstrap, install"
! grep -q "_install_agentrc_light\|AGENTRC_LIGHT_HANDLED" "$ROOT/init.sh" "$ROOT/setup-all.sh" || fail "old light install still wired"
! grep -q "Claude Code isn't installed there" "$ROOT/init.sh" "$ROOT/setup-all.sh" "$ROOT/README.md" || fail "employer still skipped"
echo "ok"
