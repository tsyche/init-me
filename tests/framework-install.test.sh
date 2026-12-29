#!/bin/bash
# framework-install.sh (and skillup, overlay-remote.sh): installs the framework
# from a local stand-in for the agentrc-framework repo, keeps the owner's files,
# migrates light installs, and keeps employer overlays off the owner's GitHub.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*"$'\n'"$out" >&2; exit 1; }
out=""

printf '[user]\n\tname = t\n\temail = t@example.com\n[init]\n\tdefaultBranch = main\n' >"$T/gitconfig"
export GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_CONFIG_NOSYSTEM=1
export FRAMEWORK_URL="$T/fw.git" FRAMEWORK_SKIP_TRUSTED=1 OVERLAY_URL=""
unset MACHINE_TYPE

# The framework repo, shaped like export-framework.sh output.
W="$T/fw-work"
put() { mkdir -p "$(dirname "$W/$1")"; printf '%s\n' "$2" >"$W/$1"; }
publish() { git -C "$W" add -A && git -C "$W" commit -qm "$1" && git -C "$W" push -q origin HEAD; }
git init -q --bare "$T/fw.git"
git init -q "$W"
git -C "$W" remote add origin "$T/fw.git"
mkdir -p "$W/.agentrc/scripts"
cat >"$W/.agentrc/scripts/agent-config.sh" <<'EOF'
#!/bin/bash
# Stand-in for agentrc's agent-config.sh absorb: live additions with no build
# record go to settings.personal.json; settings.json = base + personal.
set -euo pipefail
c="$HOME/.claude" last="$HOME/.cache/agentrc/settings.last.json"
[[ "$1" == absorb ]] || exit 2
[[ ! -f "$c/settings.json" || -e "$last" ]] || cp "$c/settings.json" "$c/settings.personal.json"
p='{}'; [[ ! -f "$c/settings.personal.json" ]] || p="$(cat "$c/settings.personal.json")"
jq -s '.[0] * .[1]' "$c/settings.base.json" <(echo "$p") >"$c/settings.json"
mkdir -p "$(dirname "$last")" && cp "$c/settings.json" "$last"
cat "$HOME/.codex/AGENTS.base.md" "$c/CLAUDE.personal.md" >"$HOME/.codex/AGENTS.md"
EOF
chmod +x "$W/.agentrc/scripts/agent-config.sh"
put .agentrc/FRAMEWORK_VERSION 'source_commit=abc'
put .agentrc/scripts/sync.sh v1
put .claude/CLAUDE.md $'framework rules\n@~/.claude/CLAUDE.personal.md'
put .claude/settings.base.json '{"base": true}'
put .claude/CLAUDE.personal.example.md 'starter'
put .claude/.gitignore '.DS_Store'
for s in commit-message next-up plan-up audit-plans idea idea-vet qa-verify deeper caveman ship-plan audit-skills generate-gtg req-score; do put ".claude/skills/$s/SKILL.md" v1; done
put .claude/scripts/audit-last.sh v1
chmod +x "$W/.claude/scripts/audit-last.sh"
put .claude/agents/ship-qa.md v1
put .codex/AGENTS.base.md 'codex base'
ln -s ../.claude/skills "$W/.codex/skills"
publish v1

H=""
run() { # ANSWERS [script] — run as $H; sets out, returns the exit status
  out="$(HOME="$H" "${2:-$ROOT/scripts/framework-install.sh}" 2>&1 <<<"${1:-}")"
}
is() { [[ "$(cat "$H/$1" 2>/dev/null)" == "$2" ]] || fail "$1: expected '$2', got '$(cat "$H/$1" 2>&1)'"; }
og() { git --git-dir="$H/.agentrc/.git" --work-tree="$H" -C "$H" "$@"; }
stamp() { cat "$H/.local/state/skillup/framework" 2>/dev/null || true; }
new_home() { H="$T/$1"; mkdir -p "$H/.claude"; echo '# mine' >"$H/.zshrc.local"; }

## Refusals ##

new_home personal
mkdir -p "$H/.agentrc/.git"
! MACHINE_TYPE=family run || fail "ran over a full agentrc checkout"
[[ "$out" == *"full agentrc checkout"* ]] || fail "unclear refusal"
new_home personal2
! MACHINE_TYPE=personal run || fail "installed on a personal machine"
[[ ! -e "$H/.agentrc" && ! -e "$H/.local/share/agentrc-framework" ]] || fail "refusal left files"

## Fresh family machine (set up with the 2026-12-20 baseline) ##

new_home fam
cp "$ROOT/config/family-claude-settings.json" "$H/.claude/settings.json"
echo 'my own rules' >"$H/.claude/CLAUDE.md"
mkdir -p "$H/.claude/projects/p/memory"
echo 'a memory' >"$H/.claude/projects/p/memory/m.md"
echo '{}' >"$H/.claude/projects/p/session.jsonl"
# Questions, in order: deeper, caveman, ship-plan, qa-verify, treasure hunt, business ideas.
MACHINE_TYPE=family run $'\n\n\n\n\ny' || fail "fresh install failed"
is .claude/skills/commit-message/SKILL.md v1
[[ ! -e "$H/.claude/skills/req-score" ]] || fail "installed a skill outside the lists"
is .claude/skills/idea/SKILL.md v1
[[ ! -e "$H/.claude/skills/qa-verify" ]] || fail "a default no was installed"
is .claude/skills/deeper/SKILL.md v1
is .claude/skills/caveman/SKILL.md v1
is .claude/skills/generate-gtg/SKILL.md v1
is .claude/skills/idea-vet/SKILL.md v1
[[ ! -e "$H/.claude/skills/audit-skills" ]] || fail "installed an unshipped skill"
[[ ! -e "$H/.claude/skills/ship-plan" && ! -e "$H/.claude/agents/ship-qa.md" ]] || fail "declined ship-plan or its agents installed"
inbox="$H/.claude/projects/_global/memory/ideas.md"
vetlog="$H/.claude/plans/ledger/idea-vet-log.md"
# /idea reads only the first 12 lines, so the marker has to be in them.
grep -qxF '<!-- new ideas below this line -->' <<<"$(head -12 "$inbox" 2>&1)" || fail "no starter idea inbox"
[[ "$(grep -cxE '## (To vet|Vetted)' "$vetlog")" == 2 ]] || fail "no starter vet log"
echo '- 2026-01-01 [x] my idea' >>"$inbox"
[[ ! -e "$H/.claude/.gitignore" ]] || fail "installed the export's .gitignore"
[[ -x "$H/.claude/scripts/audit-last.sh" ]] || fail "lost the executable bit"
[[ -L "$H/.codex/skills" ]] || fail ".codex/skills not a link"
is .claude/CLAUDE.personal.md 'my own rules'
[[ "$(head -1 "$H/.claude/CLAUDE.md")" == 'framework rules' ]] || fail "framework CLAUDE.md not installed"
[[ "$(jq -c . "$H/.claude/settings.json")" == '{"base":true}' ]] || fail "shipped baseline not replaced"
[[ ! -e "$H/.claude/settings.personal.json" ]] || fail "absorbed an unedited baseline"
cmp -s "$ROOT/config/family-claude-settings.json" "$H"/.agentrc/backup/*/.claude/settings.json || fail "baseline not backed up"
[[ "$(cat "$H/.codex/AGENTS.md")" == *'my own rules'* ]] || fail "Codex AGENTS.md not built"
[[ "$(og config agentrc.role)" == overlay && "$(og config agentrc.machineType)" == family ]] || fail "overlay not marked"
tracked="$(og ls-files)"
[[ "$tracked" == *"_global/memory/ideas.md"* && "$tracked" == *"ledger/idea-vet-log.md"* ]] || fail "overlay misses the idea files: $tracked"
[[ "$tracked" == *".claude/CLAUDE.personal.md"* && "$tracked" == *"projects/p/memory/m.md"* ]] || fail "overlay misses personal files: $tracked"
[[ "$tracked" != *session.jsonl* && "$tracked" != *skills* && "$tracked" != *"settings.json"$'\n'* ]] || fail "overlay tracks non-personal files: $tracked"
[[ -z "$(og remote)" ]] || fail "overlay got a remote"
[[ "$(grep -c '^alias skillup=' "$H/.zshrc.local")" == 1 ]] || fail "skillup alias missing"

[[ "$(stamp)" =~ ^[0-9]{10}\ "$(git -C "$W" rev-parse HEAD)"$ ]] || fail "wrong framework stamp: '$(stamp)'"
MACHINE_TYPE=family run || fail "rerun after an idea failed"
grep -q 'my idea' "$inbox" || fail "rerun overwrote the idea inbox"
commits="$(og rev-list --count HEAD)"
MACHINE_TYPE=family run || fail "rerun failed"
[[ "$out" == *"0 updated, 0 added, 0 removed"* && "$(og rev-list --count HEAD)" == "$commits" ]] || fail "rerun not a no-op"
run || fail "rerun without MACHINE_TYPE failed (type not remembered)"

## Optional skills ##

# Prompts are invisible here (stdin is no terminal), so check their effect.
run $'n\nn\nn\nn\nn\nn' || fail "update with saved answers failed"
[[ "$out" == *"0 updated, 0 added, 0 removed"* ]] || fail "asked again about an answered skill"
# Changing answers: caveman (edited here) and generate-gtg go, ship-plan comes.
echo mine >"$H/.claude/skills/caveman/SKILL.md"
out="$(HOME="$H" "$ROOT/update-skills.sh" --skills 2>&1 <<<$'\nn\ny\n\nn\n\nn')" || fail "--skills failed"
[[ ! -e "$H/.claude/skills/generate-gtg" && "$out" == *"removed: .claude/skills/generate-gtg (not chosen"* ]] || fail "a no did not remove the skill"
is .claude/skills/caveman/SKILL.md mine
[[ "$out" == *"caveman was edited on this machine (not chosen"* ]] || fail "edited skill not asked about"
is .claude/skills/ship-plan/SKILL.md v1
is .claude/agents/ship-qa.md v1
is .claude/skills/deeper/SKILL.md v1
is .claude/skills/idea-vet/SKILL.md v1
# A setup run asks again, with the last answers as defaults: Enter changes nothing.
FRAMEWORK_ASK_SKILLS=all run $'\n\n\n\n\n\n' || fail "setup rerun failed"
[[ "$out" == *"0 added, 0 removed"* && -e "$H/.claude/skills/ship-plan" && ! -e "$H/.claude/skills/generate-gtg" ]] || fail "last answers not kept as defaults"
FRAMEWORK_ASK_SKILLS=all run $'\n\nn\n\ny\nn' || fail "second change failed"
[[ ! -e "$H/.claude/skills/ship-plan" && ! -e "$H/.claude/agents/ship-qa.md" ]] || fail "ship-plan or its agents left behind"
is .claude/skills/generate-gtg/SKILL.md v1
[[ ! -e "$H/.claude/skills/idea-vet" && -e "$vetlog" ]] || fail "idea-vet not removed, or its log was"
! out="$(HOME="$H" "$ROOT/scripts/framework-install.sh" --bogus 2>&1)" || fail "unknown option accepted"

# An edited skill goes after a yes, with a backup.
echo mine >"$H/.claude/skills/deeper/SKILL.md"
FRAMEWORK_ASK_SKILLS=all run $'n\n\n\n\n\n\ny' || fail "removing an edited skill failed"
[[ ! -e "$H/.claude/skills/deeper" ]] || fail "edited skill kept after a yes"
grep -qx mine "$H"/.agentrc/backup/*/.claude/skills/deeper/SKILL.md || fail "edited skill removed without a backup"
rm -r "$H/.agentrc/backup"

## Updates ##

echo mine >"$H/.claude/skills/commit-message/SKILL.md"
put .claude/skills/commit-message/SKILL.md v2
put .claude/skills/next-up/SKILL.md v2
put .agentrc/scripts/sync.sh v2
rm -r "$W/.claude/skills/plan-up"
put .claude/skills/pr-summary/SKILL.md v2
publish 'Second framework drop'

before="$(stamp)"
run n || fail "declined update failed"
[[ "$(tail -1 <<<"$out")" == *"NOT installed"* && "$(stamp)" == "$before" ]] || fail "declined update looks installed"
# skillup --all goes on to the repos, so it says it again at the end.
out="$(HOME="$H" "$ROOT/update-skills.sh" --all 2>&1 <<<n)" || true
[[ "$(tail -1 <<<"$out")" == *"framework"*"NOT installed"* ]] || fail "--all: declined framework not named last"
[[ "$out" == *"Second framework drop"* ]] || fail "incoming log not shown"
is .claude/skills/next-up/SKILL.md v1
[[ -e "$H/.claude/skills/plan-up" ]] || fail "declined update still changed files"

run $'y\nn' || fail "update failed"
[[ "$(stamp)" == *" $(git -C "$W" rev-parse HEAD)" ]] || fail "stamp not moved by an update"
is .claude/skills/next-up/SKILL.md v2
is .agentrc/scripts/sync.sh v2
is .claude/skills/pr-summary/SKILL.md v2
is .claude/skills/commit-message/SKILL.md mine
[[ ! -e "$H/.claude/skills/plan-up" ]] || fail "dropped skill not removed"
[[ "$out" == *".claude/skills/commit-message was edited on this machine"* ]] || fail "no warning for an edited skill"

put .claude/skills/commit-message/SKILL.md v3
publish third
run $'y\ny' || fail "replace-edited update failed"
is .claude/skills/commit-message/SKILL.md v3
[[ "$(cat "$H"/.agentrc/backup/*/.claude/skills/commit-message/SKILL.md)" == mine ]] || fail "edited skill not backed up"

echo stray >"$H/.local/share/agentrc-framework/stray"
! run || fail "used a framework clone with local changes"
rm "$H/.local/share/agentrc-framework/stray"

## Overlay remote, and a second machine starting from it ##

git init -q --bare "$T/fam-overlay.git"
! run "" "$ROOT/scripts/overlay-remote.sh" || fail "overlay-remote.sh ran with no URL"
out="$(HOME="$H" "$ROOT/scripts/overlay-remote.sh" "$T/fam-overlay.git" 2>&1)" || fail "family overlay push failed"
new_home fam2
OVERLAY_URL="$T/fam-overlay.git" MACHINE_TYPE=family run || fail "second-machine install failed"
is .claude/CLAUDE.personal.md 'my own rules'
is .claude/projects/p/memory/m.md 'a memory'

## Migration from the light (skills-only) install, with an edited settings.json ##

new_home light
L="$T/light-src/.claude"
for s in commit-message next-up; do mkdir -p "$L/skills/$s" && echo light >"$L/skills/$s/SKILL.md"; done
(source "$ROOT/scripts/agentrc-light.sh" && _install_agentrc_light "$T/light-src" "$H/.claude" >/dev/null 2>&1) || true
[[ -f "$H/.claude/.agentrc-light-installed" ]] || fail "light install fixture failed"
mkdir -p "$H/.claude/skills/caveman" && echo light >"$H/.claude/skills/caveman/SKILL.md"
(source "$ROOT/scripts/agentrc-light.sh" && _light_record "$H/.claude" skills/caveman "$(_light_hash "$H/.claude" skills/caveman)")
echo mine >"$H/.claude/skills/next-up/SKILL.md"
echo '{"mine": true}' >"$H/.claude/settings.json"
MACHINE_TYPE=family run $'\nn\n\n\n\n\nn' || fail "migration failed"
[[ ! -e "$H/.claude/skills/caveman" ]] || fail "declined skill from the light install left behind"
is .claude/skills/commit-message/SKILL.md v3
is .claude/skills/next-up/SKILL.md mine
[[ "$out" == *"next-up was edited on this machine"* ]] || fail "edited light skill not reported"
[[ "$out" != *"commit-message was edited"* ]] || fail "unedited light skill reported as edited"
[[ "$(jq -c . "$H/.claude/settings.json")" == '{"base":true,"mine":true}' ]] || fail "edited settings not absorbed"
[[ ! -e "$H/.claude/.agentrc-light-installed" ]] || fail "light record left behind"

## Employer ##

new_home emp
! OVERLAY_URL="git@github.com:tsyche/overlay.git" MACHINE_TYPE=employer run || fail "employer overlay cloned from the owner's GitHub"
[[ ! -e "$H/.agentrc/.git" ]] || fail "refused clone left an overlay"
MACHINE_TYPE=employer run || fail "employer install failed"
[[ ! -e "$H/.claude/skills/ship-plan" ]] || fail "ship-plan installed on an employer machine without a yes"
[[ "$(og config agentrc.skills-deeper)" == yes && -z "$(og config agentrc.skills-caveman || true)" ]] || fail "saved an answer nobody gave"
FRAMEWORK_ASK_SKILLS=all run $'y\ny\ny\ny\ny\ny' || fail "employer yes to everything failed"
is .claude/skills/ship-plan/SKILL.md v1
[[ ! -e "$H/.claude/skills/generate-gtg" && ! -e "$H/.claude/skills/idea-vet" && -z "$(og config --get-regexp 'agentrc.skills-(treasure|business)' || true)" ]] || fail "employer machine asked about or given a never skill"
is .claude/CLAUDE.personal.md starter
is .claude/skills/qa-verify/SKILL.md v1
[[ ! -e "$H/.claude/skills/idea" && ! -e "$H/.claude/projects/_global" ]] || fail "family-only skill or its inbox on an employer machine"
for url in git@github.com:tsyche/x.git https://github.com/TSYCHE/x https://tsyche@github.com/other/x.git ssh://git@github.com/tsyche/x; do
  ! out="$(HOME="$H" "$ROOT/scripts/overlay-remote.sh" "$url" 2>&1)" || fail "employer remote allowed: $url"
done
[[ -z "$(og remote)" ]] || fail "refused remote was still added"
git init -q --bare "$T/emp-overlay.git"
out="$(HOME="$H" "$ROOT/scripts/overlay-remote.sh" "$T/emp-overlay.git" 2>&1)" || fail "employer push to an allowed remote failed"
og remote set-url origin git@github.com:tsyche/x.git
! MACHINE_TYPE=family run || fail "employer machine downgraded by MACHINE_TYPE, or owner remote accepted"
[[ "$out" == *"framework owner's GitHub"* ]] || fail "unclear employer remote refusal"

## skillup and the shipped-baseline list ##

new_home none
! run "" "$ROOT/update-skills.sh" || fail "skillup installed without a yes"
[[ "$out" == *"Nothing changed"* && ! -e "$H/.agentrc" ]] || fail "skillup refusal changed files"
grep -qxF "$(git hash-object --no-filters "$ROOT/config/family-claude-settings.json")" "$ROOT/config/family-claude-settings.shipped" ||
  fail "config/family-claude-settings.json changed: add its hash to config/family-claude-settings.shipped"
echo "framework install: ok"
