#!/bin/bash
# setup-all.sh offers framework.env on personal machines only: job-search and
# other personal settings must never be prompted for on employer/family ones.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

# Run the real Step 5 block with stubs for everything around it.
step="$(sed -n '/^# agentrc: no setup needed/,/^fi$/p' "$ROOT/setup-all.sh")"
[[ "$step" == *framework-env.sh* ]] || fail "Step 5 does not run framework-env.sh"
mkdir -p "$T/home/.agentrc/scripts" "$T/Repos/init-me/scripts"
# shellcheck disable=SC2016
printf '#!/bin/bash\ntouch "$HOME/ran"\nexit "${STUB_RC:-0}"\n' > "$T/home/.agentrc/scripts/framework-env.sh"
chmod +x "$T/home/.agentrc/scripts/framework-env.sh"
{ cat "$ROOT/scripts/agentrc-light.sh"; echo '_install_family_claude_settings() { :; }'; } > "$T/Repos/init-me/scripts/agentrc-light.sh"

run_step5() {
  rm -f "$T/home/ran"
  HOME="$T/home" AGENTRC_DEST="$T/home/.claude" REPOS_DIR="$T/Repos" MACHINE_TYPE="$1" \
    bash -c "set -euo pipefail; info() { :; }; warn() { echo \"\$*\"; }; $step"
}
for type in employer family; do
  run_step5 "$type" > /dev/null
  [[ ! -e "$T/home/ran" ]] || fail "ran on a $type machine"
done
run_step5 personal > /dev/null
[[ -e "$T/home/ran" ]] || fail "did not run on a personal machine"
out="$(STUB_RC=1 run_step5 personal)" || fail "a failure aborted setup"
[[ "$out" == *"framework-env.sh failed"* ]] || fail "failure not reported"

# The skillup alias goes only to family machines that have the skills.
rc="$T/home/.zshrc.local"
echo '# mine' > "$rc"
run_step5 family > /dev/null
! grep -q skillup "$rc" || fail "skillup alias added without the skills"
mkdir -p "$T/home/.claude" && touch "$T/home/.claude/.agentrc-light-installed"
for type in employer personal; do run_step5 "$type" > /dev/null; done
! grep -q skillup "$rc" || fail "skillup alias added on a non-family machine"
run_step5 family > /dev/null
grep -q '^alias skillup=' "$rc" || fail "skillup alias missing on a family machine with the skills"
echo "framework-env: ok"
