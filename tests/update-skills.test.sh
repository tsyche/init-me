#!/bin/bash
# update-skills.sh: refreshes only allowlisted items, never silently replaces
# something edited or deleted on the machine, and leaves no token behind.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

export HOME="$T/home" GIT_CONFIG_NOSYSTEM=1
export AGENTRC_URL="file://$T/repo"
D="$HOME/.claude"
mkdir -p "$HOME"
git config --global user.name t
git config --global user.email t@example.com
git config --global init.defaultBranch main

# A real git repo as agentrc.
c="$T/repo/.claude"
put() { mkdir -p "$(dirname "$c/$1")"; echo "$2" > "$c/$1"; }
publish() { git -C "$T/repo" add -A && git -C "$T/repo" commit -qm x; }
git init -q "$T/repo"
for s in commit-message next-up plan-up migration audit-plans req-score; do put "skills/$s/SKILL.md" v1; done
put skills/plan-up/references/old.md v1
put skills/audit-plans/references/watch-list.md private-repo
put scripts/audit-last.sh v1
put scripts/tracker.py v1
publish

out=""
run() { out="$(GITHUB_TOKEN=s3cret-token "$ROOT/update-skills.sh" 2>&1 <<<"${1:-}")"; } # $1: answers
is() { [[ "$(cat "$D/$1" 2>/dev/null)" == "$2" ]] || fail "$1: expected '$2', got '$(cat "$D/$1" 2>&1)'"$'\n'"$out"; }

# Refuses where the skills were never installed, and on a personal machine.
! run || fail "installed skills on a machine that never had them"
[[ ! -e "$D/skills" ]] || fail "refusal still wrote files"
mkdir -p "$HOME/.agentrc/.git" "$D/skills/next-up"
! run || fail "ran over a full agentrc checkout"
rm -rf "$HOME/.agentrc" "$D"

# shellcheck source=scripts/agentrc-light.sh
(source "$ROOT/scripts/agentrc-light.sh" && _install_agentrc_light "$T/repo" "$D" >/dev/null)
run || fail "no-op run failed: $out"
[[ ! -e "$HOME/.zshrc.local" ]] || fail "created .zshrc.local, which blocks bootstrap's template"
echo '# mine' > "$HOME/.zshrc.local"
run || fail "alias run failed: $out"
run || fail "second alias run failed: $out"
[[ "$(head -1 "$HOME/.zshrc.local")" == '# mine' ]] || fail "existing .zshrc.local content lost"
[[ "$(grep -c '^alias skillup=' "$HOME/.zshrc.local")" == 1 ]] || fail "skillup alias missing or duplicated"
[[ "$(grep -c '^# help: skillup: ' "$HOME/.zshrc.local")" == 1 ]] || fail "skillup not tagged for helpme"
[[ "$out" == *"0 updated, 0 added"*"0 left as they are, 0 failed"* ]] || fail "fresh install not seen as current: $out"

# Upstream moves; this machine edited two skills, deleted one, and has its own
# file where the private list would be.
echo mine > "$D/skills/next-up/SKILL.md"
echo mine > "$D/skills/migration/notes.md"
rm -r "$D/skills/commit-message"
echo owner > "$D/skills/audit-plans/references/watch-list.md"
for s in commit-message next-up plan-up audit-plans; do put "skills/$s/SKILL.md" v2; done
rm "$c/skills/plan-up/references/old.md"
put skills/pr-summary/SKILL.md v2
put skills/audit-plans/references/watch-list.md private-repo-2
put scripts/audit-last.sh v2
publish

run "" || fail "run failed: $out" # no answers: nothing of the owner's changes
is skills/plan-up/SKILL.md v2
[[ ! -e "$D/skills/plan-up/references/old.md" ]] || fail "file removed upstream survived"
is scripts/audit-last.sh v2
is skills/pr-summary/SKILL.md v2
is skills/audit-plans/SKILL.md v2
is skills/audit-plans/references/watch-list.md owner
is skills/next-up/SKILL.md mine
is skills/migration/notes.md mine
[[ ! -e "$D/skills/commit-message" ]] || fail "deleted skill came back unasked"
[[ "$out" == *"skills/next-up was edited on this machine"* ]] || fail "no warning for an edited skill: $out"
[[ "$out" != *"skills/migration was edited"* ]] || fail "asked about a skill with no new version"
[[ ! -e "$D/skills-backup" ]] || fail "backup left for unedited skills"
[[ ! -e "$D/skills/req-score" && ! -e "$D/scripts/tracker.py" ]] || fail "leaked a non-allowlisted item"

run $'y\ny' || fail "run failed: $out"
is skills/next-up/SKILL.md v2
is skills/commit-message/SKILL.md v2
is skills/migration/notes.md mine
[[ "$(cat "$D"/skills-backup/*/skills/next-up/SKILL.md)" == mine ]] || fail "edited skill not backed up"

# Machines set up before the install record existed: a difference is asked about.
rm "$D/.agentrc-light-installed"
put skills/plan-up/SKILL.md v3
publish
run "" || fail "run failed: $out"
is skills/plan-up/SKILL.md v2
[[ "$out" == *"skills/plan-up differs and may have been edited"* ]] || fail "no-record case not reported: $out"

# A failed download changes nothing and says why.
! AGENTRC_URL="file://$T/nope" run || fail "failed download reported success"
[[ "$out" == *"Could not download agentrc"* ]] || fail "unclear download error: $out"

# No trace of the token.
! grep -rq s3cret-token "$HOME" || fail "token written to disk"
[[ "$out" != *s3cret-token* ]] || fail "token printed"
[[ -z "$(git config --global --get-all credential.helper || true)" ]] || fail "credential.helper changed"
echo "update skills: ok"
