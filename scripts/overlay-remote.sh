#!/bin/bash
# Give this machine's overlay repo (~/.agentrc/.git, made by framework-install.sh)
# a remote and push it, so it is backed up and another machine can start from it
# (framework-install.sh asks for this URL on a new machine).
#
# Usage: overlay-remote.sh URL
#   URL: an empty private repo you created, on your own account.
# Refuses the framework owner's GitHub on employer machines: work data must
# never reach a personal remote.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OVERLAY_GIT="$HOME/.agentrc/.git"
die() { echo "[overlay-remote] ERROR: $*" >&2; exit 1; }
og() { git --git-dir="$OVERLAY_GIT" --work-tree="$HOME" -C "$HOME" "$@"; }

# shellcheck source=scripts/agentrc-light.sh
source "$ROOT/scripts/agentrc-light.sh"

url="${1:-}"
[[ -n "$url" ]] || { sed -n '2,9s/^# \{0,1\}//p' "$0" >&2; exit 2; }
[[ -e "$OVERLAY_GIT" && "$(og config --get agentrc.role || true)" == overlay ]] ||
  die "No overlay repo here. Run framework-install.sh first."
type="$(og config --get agentrc.machineType || true)"
overlay_url_allowed "$url" "$type" ||
  die "Employer machine: refusing $url (the framework owner's GitHub). Use a remote your employer allows."

if og remote get-url origin >/dev/null 2>&1; then
  og remote set-url origin "$url"
else
  og remote add origin "$url"
fi
og push -u origin HEAD
echo "[overlay-remote] Pushed. On another machine, give $url when framework-install.sh asks for an overlay repo."
