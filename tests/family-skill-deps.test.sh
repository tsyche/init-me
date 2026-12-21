#!/bin/bash
# Family machines got skills whose helper script was never shipped, and a setup
# hint for a skill they didn't have (found in the family VM test 2026-12-21).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

# shellcheck source=scripts/agentrc-light.sh
source "$ROOT/scripts/agentrc-light.sh"
c="$T/src/.claude"
mkdir -p "$c/skills/system-cleanup" "$c/skills/commit-message" "$c/scripts"
# shellcheck disable=SC2088  # literal ~ as written in skills
echo '~/.claude/scripts/check-skill-model.py x' > "$c/skills/system-cleanup/SKILL.md"
# shellcheck disable=SC2088
echo '~/.claude/scripts/not-shipped.sh' > "$c/skills/commit-message/SKILL.md"
echo 'version = 1' > "$c/skills/model-tiers.toml"
touch "$c/scripts/check-skill-model.py" "$c/scripts/not-shipped.sh"

mkdir -p "$c/skills/audit-plans/references"
echo x > "$c/skills/audit-plans/SKILL.md"
echo private-repo > "$c/skills/audit-plans/references/watch-list.md"

out="$(_install_agentrc_light "$T/src" "$T/dest")" || fail "install returned non-zero"
for f in skills/system-cleanup/SKILL.md skills/model-tiers.toml scripts/check-skill-model.py; do
  [[ -f "$T/dest/$f" ]] || fail "not installed: $f"
done
[[ -f "$T/dest/skills/audit-plans/SKILL.md" ]] || fail "audit-plans not installed"
[[ ! -e "$T/dest/skills/audit-plans/references/watch-list.md" ]] || fail "leaked: private repo list"
grep -q 'WARNING: .*not-shipped.sh' <<<"$out" || fail "missing helper script not reported"
! grep -q 'needs scripts/check-skill-model.py' <<<"$out" || fail "shipped helper reported missing"

# The closing hint only names /system-cleanup where it is installed.
hint="$(grep -B1 'Run /system-cleanup' "$ROOT/setup-all.sh")"
mkdir -p "$T/none"
run() { AGENTRC_DEST="$1" bash -c "set -euo pipefail; info() { echo \"\$*\"; }; $hint
fi"; }
[[ -z "$(run "$T/none")" ]] || fail "hint shown without the skill"
[[ "$(run "$T/dest")" == *"/system-cleanup"* ]] || fail "hint missing with the skill"
echo "family skill deps: ok"
