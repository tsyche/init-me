#!/bin/bash
# ~/.agents/skills must link to ~/.claude/skills on framework machines too: the
# link step ran before the framework installed the skills, so family and
# employer machines never got it (VM test 2026-12-21).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
info() { echo "$*"; }
warn() { echo "WARNING: $*"; }

# shellcheck source=scripts/agentrc-light.sh
source "$ROOT/scripts/agentrc-light.sh"

# Skills present: linked.
H="$T/linked"; mkdir -p "$H/.claude/skills"
HOME="$H" _link_agents_skills "$H/.claude" >/dev/null
[[ "$(readlink "$H/.agents/skills")" == "$H/.claude/skills" ]] || fail "not linked"
# Rerun: left as is.
out="$(HOME="$H" _link_agents_skills "$H/.claude")"
[[ "$out" == *"already symlinked"* ]] || fail "rerun: $out"

# No skills: nothing created.
H="$T/none"; mkdir -p "$H/.claude"
HOME="$H" _link_agents_skills "$H/.claude" >/dev/null
[[ ! -e "$H/.agents/skills" ]] || fail "linked with no skills"

# A real directory is never replaced.
H="$T/dir"; mkdir -p "$H/.claude/skills" "$H/.agents/skills"
out="$(HOME="$H" _link_agents_skills "$H/.claude")"
[[ ! -L "$H/.agents/skills" && "$out" == *"not a symlink"* ]] || fail "replaced a real dir: $out"

# setup-all links only after the framework install has put the skills in place.
fw="$(grep -n '_framework_setup "' "$ROOT/setup-all.sh" | head -1 | cut -d: -f1)"
link="$(grep -n '^_link_agents_skills ' "$ROOT/setup-all.sh" | head -1 | cut -d: -f1)"
[[ -n "$fw" && -n "$link" ]] || fail "setup-all.sh: missing _framework_setup or _link_agents_skills call"
(( link > fw )) || fail "setup-all.sh links ~/.agents/skills (line $link) before the framework install (line $fw)"
echo "agents skills link: ok"
