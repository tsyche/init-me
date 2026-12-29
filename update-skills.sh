#!/bin/bash
# Update the agent framework (shared Claude/Codex skills, scripts and settings)
# on a family or employer machine. Pull init-me first, since the skill list lives
# there:
#
#   skillup   (alias in ~/.zshrc.local), or:
#   git -C ~/Repos/init-me pull --ff-only && ~/Repos/init-me/update-skills.sh
#
# On family machines it then updates the setup repos too (scripts/update-repos.sh),
# without a token. `skillup --all` does that on any machine, with or without the
# framework; employer machines need a short-lived GitHub token for it.
# `skillup --skills` only asks about the optional skills again.
#
# A machine that still has the old skills-only install is migrated on the first
# run. The work is done by scripts/framework-install.sh: incoming changes are
# shown before they are applied, and nothing edited here is replaced without a yes.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=scripts/agentrc-light.sh
source "$ROOT/scripts/agentrc-light.sh"

has_framework() { [[ -e "$HOME/.agentrc/.git" || -f "$HOME/.claude/.agentrc-light-installed" ]]; }
is_family() { # the stored type, else a key that only family machines have
  if [[ -e "$HOME/.agentrc/.git" ]]; then
    [[ "$(git --git-dir="$HOME/.agentrc/.git" config --get agentrc.role || true)" == overlay &&
      "$(git --git-dir="$HOME/.agentrc/.git" config --get agentrc.machineType || true)" == family ]]
  else
    [[ "${MACHINE_TYPE:-family}" == family && -f "$DOTFILE_KEY" ]]
  fi
}

mode="${1:-}"
[[ "$mode" != --all || $# == 1 ]] || { echo "[update-skills] --all takes no other options." >&2; exit 2; }

if ! has_framework && [[ "$mode" != --all ]] && { [[ -n "$mode" ]] || ! is_family; }; then
  # Refresh only: setup is where an owner chooses whether to install it at all.
  read -r -p "[update-skills] The agent framework is not installed here. Install it now? [y/N] " answer || answer=""
  [[ "$answer" =~ ^[Yy]$ ]] || { echo "[update-skills] Nothing changed."; exit 1; }
elif ! has_framework; then
  echo "[update-skills] The agent framework is not installed here; updating only the repos."
  exec "$ROOT/scripts/update-repos.sh"
fi

[[ -z "$mode" || "$mode" == --all ]] || exec "$ROOT/scripts/framework-install.sh" "$@"
if [[ "$mode" != --all ]] && ! is_family; then
  rc=0
  "$ROOT/scripts/framework-install.sh" || rc=$?
  # The first install is what stores the type, so look again.
  is_family || exit "$rc"
else
  # update-repos.sh ends with the trusted-copies review, so skip the hint here.
  rc=0
  FRAMEWORK_SKIP_TRUSTED=1 "$ROOT/scripts/framework-install.sh" || rc=1
fi
((rc == 0)) || echo "[update-skills] WARNING: the framework update failed; continuing with the repos." >&2
"$ROOT/scripts/update-repos.sh" || rc=1
# The framework question has scrolled away by now, so repeat a no.
fw="${FRAMEWORK_DIR:-$HOME/.local/share/agentrc-framework}"
if [[ -d "$fw/.git" && -n "$(git -C "$fw" log --oneline 'HEAD..@{u}' 2>/dev/null || true)" ]]; then
  echo "[update-skills] WARNING: the agent framework update was downloaded but NOT installed. To install it, run \`skillup\` and answer y." >&2
fi
exit "$rc"
