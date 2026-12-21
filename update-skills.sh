#!/bin/bash
# Update the agent framework (shared Claude/Codex skills, scripts and settings)
# on a family or employer machine. Pull init-me first, since the skill list lives
# there:
#
#   skillup   (alias in ~/.zshrc.local), or:
#   git -C ~/Repos/init-me pull --ff-only && ~/Repos/init-me/update-skills.sh
#
# A machine that still has the old skills-only install is migrated on the first
# run. The work is done by scripts/framework-install.sh: incoming changes are
# shown before they are applied, and nothing edited here is replaced without a yes.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"

# Refresh only: setup is where an owner chooses whether to install it at all.
if [[ ! -e "$HOME/.agentrc/.git" && ! -f "$HOME/.claude/.agentrc-light-installed" ]]; then
  read -r -p "[update-skills] The agent framework is not installed here. Install it now? [y/N] " answer || answer=""
  [[ "$answer" =~ ^[Yy]$ ]] || { echo "[update-skills] Nothing changed."; exit 1; }
fi
exec "$ROOT/scripts/framework-install.sh" "$@"
