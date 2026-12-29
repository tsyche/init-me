#!/bin/bash
# Update the agent framework (shared Claude/Codex skills, scripts and settings)
# on a family or employer machine. Pull init-me first, since the skill list lives
# there:
#
#   skillup   (alias in ~/.zshrc.local), or:
#   git -C ~/Repos/init-me pull --ff-only && ~/Repos/init-me/update-skills.sh
#
# `skillup --all` then also updates the setup repos (scripts/update-repos.sh),
# with or without the framework. It asks for a short-lived GitHub token.
#
# A machine that still has the old skills-only install is migrated on the first
# run. The work is done by scripts/framework-install.sh: incoming changes are
# shown before they are applied, and nothing edited here is replaced without a yes.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"

if [[ "${1:-}" == --all ]]; then
  [[ $# == 1 ]] || { echo "[update-skills] --all takes no other options." >&2; exit 2; }
  rc=0
  if [[ -e "$HOME/.agentrc/.git" || -f "$HOME/.claude/.agentrc-light-installed" ]]; then
    # update-repos.sh ends with the trusted-copies review, so skip the hint here.
    FRAMEWORK_SKIP_TRUSTED=1 "$ROOT/scripts/framework-install.sh" || {
      rc=1
      echo "[update-skills] WARNING: the framework update failed; continuing with the repos." >&2
    }
  else
    echo "[update-skills] The agent framework is not installed here; updating only the repos."
  fi
  "$ROOT/scripts/update-repos.sh" || rc=1
  # The framework question has scrolled away by now, so repeat a no.
  fw="${FRAMEWORK_DIR:-$HOME/.local/share/agentrc-framework}"
  if [[ -d "$fw/.git" && -n "$(git -C "$fw" log --oneline 'HEAD..@{u}' 2>/dev/null || true)" ]]; then
    echo "[update-skills] WARNING: the agent framework update was downloaded but NOT installed. To install it, run \`skillup\` and answer y." >&2
  fi
  exit "$rc"
fi

# Refresh only: setup is where an owner chooses whether to install it at all.
if [[ ! -e "$HOME/.agentrc/.git" && ! -f "$HOME/.claude/.agentrc-light-installed" ]]; then
  read -r -p "[update-skills] The agent framework is not installed here. Install it now? [y/N] " answer || answer=""
  [[ "$answer" =~ ^[Yy]$ ]] || { echo "[update-skills] Nothing changed."; exit 1; }
fi
exec "$ROOT/scripts/framework-install.sh" "$@"
