#!/bin/bash
# Every skill in the framework needs a yes or no per machine type. New skills
# used to be left out silently, because nothing asked. A decision is a place in
# exactly one list in scripts/agentrc-light.sh: SHARED_SKILLS,
# FAMILY_ONLY_SKILLS, OPTIONAL_SKILLS or UNSHIPPED_SKILLS.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=scripts/agentrc-light.sh
source "$ROOT/scripts/agentrc-light.sh"
fail() { echo "FAIL: $*" >&2; exit 1; }

optional=() ids=""
for line in "${OPTIONAL_SKILLS[@]}"; do
  IFS='|' read -r id fam emp names question <<<"$line"
  [[ "$id" =~ ^[a-z-]+$ && "$fam" =~ ^(yes|no|never)$ && "$emp" =~ ^(yes|no|never)$ && -n "$question" ]] || fail "bad OPTIONAL_SKILLS line: $line"
  ids="$ids$id"$'\n'
  read -r -a group <<<"$names"
  optional+=("${group[@]}")
done
[[ -z "$(sort <<<"$ids" | uniq -d)" ]] || fail "an OPTIONAL_SKILLS id is used twice"
decided="$(printf '%s\n' "${SHARED_SKILLS[@]}" "${FAMILY_ONLY_SKILLS[@]}" "${optional[@]}" "${UNSHIPPED_SKILLS[@]}" | sort)"
twice="$(uniq -d <<<"$decided")"
[[ -z "$twice" ]] || fail "in more than one skill list: $twice"

undecided() { comm -13 <(printf '%s\n' "$decided") <(sort -u); } # reads skill names

# The check itself must catch a new skill and accept a decided one.
[[ "$(printf 'commit-message\nbrand-new-skill\n' | undecided)" == brand-new-skill ]] || fail "a new skill is not caught"

# The real library exists only on the framework owner's machine, where new
# skills are written. Its gate lists what the framework may export, so skills
# kept private there never show up here.
gate="${FRAMEWORK_GATE:-$HOME/.agentrc/scripts/framework-check.sh}"
if [[ ! -x "$gate" ]]; then
  echo "skill decisions: ok (no skill library on this machine, lists only)"
  exit 0
fi
files="$("$gate" --list)" || fail "could not list the framework's files with $gate"
library="$(sed -n 's|^\.claude/skills/\([^/]*\).*|\1|p' <<<"$files" | sort -u)"
[[ -n "$library" ]] || fail "$gate listed no skills"
new="$(undecided <<<"$library")"
[[ -z "$new" ]] || fail "no decision yet for: $(tr '\n' ' ' <<<"$new")
Add each to one list in scripts/agentrc-light.sh, then update docs/MACHINE_TYPES.md."
gone="$(comm -23 <(printf '%s\n' "$decided") <(printf '%s\n' "$library"))"
[[ -z "$gone" ]] || fail "listed, but not in the framework: $(tr '\n' ' ' <<<"$gone")"
echo "skill decisions: ok"
