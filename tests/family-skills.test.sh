#!/bin/bash
# The family "light" agentrc install (init.sh and setup-all.sh): copies only allowlisted skills and
# scripts, never personal job-search material, git history or memory.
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
[[ ${#FAMILY_SKILLS[@]} -gt 0 ]] || fail "allowlist empty"

# Fake agentrc clone, in the real layout (.claude/ inside the repo).
src="$T/src"
c="$src/.claude"
mkdir -p "$src/.git" "$c/memory" "$c/plans"
for s in commit-message req-score tailor-resume; do
  mkdir -p "$c/skills/$s/references"
  echo x > "$c/skills/$s/SKILL.md"
  echo x > "$c/skills/$s/references/r.md"
done
mkdir -p "$c/scripts"
for f in audit-last.sh tracker.py wesley-sync.sh '-.x.xlsx'; do echo x > "$c/scripts/$f"; done
echo x > "$c/memory/m.md"

dest="$T/dest"
out="$(_install_agentrc_light "$src" "$dest")" || fail "install returned non-zero"

# Allowlisted items arrive, including nested files.
[[ -f "$dest/skills/commit-message/references/r.md" ]] || fail "allowlisted skill missing"
[[ -f "$dest/scripts/audit-last.sh" ]] || fail "allowlisted script missing"

# Everything else stays home.
for p in skills/req-score skills/tailor-resume scripts/tracker.py \
  scripts/wesley-sync.sh 'scripts/-.x.xlsx' memory plans .git; do
  [[ ! -e "$dest/$p" ]] || fail "leaked: $p"
done

# Allowlisted names absent from the clone are reported, not fatal.
grep -q 'WARNING: skills/audit-docs not found' <<<"$out" || fail "missing skill not reported"

# A failing copy surfaces as non-zero (no silent half-install).
if [[ "$(id -u)" != 0 ]]; then
  mkdir -p "$T/ro/skills"
  chmod 500 "$T/ro/skills"
  rc=0
  _install_agentrc_light "$src" "$T/ro" >/dev/null 2>&1 || rc=$?
  chmod 700 "$T/ro/skills"
  [[ "$rc" != 0 ]] || fail "copy failure swallowed"
fi

# Both entry points use the shared function; neither copies wholesale, and
# setup-all.sh skips its own prompt when init.sh already asked.
# shellcheck disable=SC2016  # literal $ in the patterns
for f in init.sh setup-all.sh; do
  grep -q 'source "$REPOS_DIR/init-me/scripts/agentrc-light.sh"' "$ROOT/$f" || fail "$f does not use agentrc-light.sh"
  ! grep -qE 'cp -a "?\$_claude_source/(skills|scripts)' "$ROOT/$f" || fail "$f still copies wholesale"
done
grep -q '^      export AGENTRC_LIGHT_HANDLED=1$' "$ROOT/init.sh" || fail "init.sh does not mark the prompt handled"
grep -q 'AGENTRC_LIGHT_HANDLED:-' "$ROOT/setup-all.sh" || fail "setup-all.sh asks again"
echo "ok"
