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
echo '_install_family_claude_settings() { :; }' > "$T/Repos/init-me/scripts/agentrc-light.sh"

run_step5() {
  rm -f "$T/home/ran"
  HOME="$T/home" REPOS_DIR="$T/Repos" MACHINE_TYPE="$1" \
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
echo "framework-env: ok"
