#!/bin/bash
# Update the setup repos on a family or employer machine: the second half of
# `skillup --all` (update-skills.sh), after the agent framework.
#
# Family gets dotfile-matrix and untapped; employer also configgy-smalls and
# scriptorium. These machines keep no GitHub access, so this asks for a
# short-lived token, uses it only to fetch, and drops it before anything is
# shown or merged: a merge can run git hooks, which must never see it.
#
# Files only. New packages, links and scheduled jobs still need setup-all.sh.
#
# Env: MACHINE_TYPE (family|employer), used when the machine has no stored type.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPOS_DIR="$HOME/Repos"
OVERLAY_GIT="$HOME/.agentrc/.git"

info() { echo "[update-repos] $*"; }
warn() { echo "[update-repos] WARNING: $*" >&2; }
die() { echo "[update-repos] ERROR: $*" >&2; exit 1; }

# shellcheck source=scripts/agentrc-light.sh
source "$ROOT/scripts/agentrc-light.sh"

## MACHINE ##

type="${MACHINE_TYPE:-}"
if [[ -e "$OVERLAY_GIT" ]]; then
  [[ "$(git --git-dir="$OVERLAY_GIT" config --get agentrc.role || true)" == overlay ]] ||
    die "This is a personal machine. Update its repos with git."
  stored="$(git --git-dir="$OVERLAY_GIT" config --get agentrc.machineType || true)"
  [[ -z "$stored" ]] || type="$stored"
fi
if [[ -z "$type" ]]; then
  echo "Whose machine is this?  1) family/other person   2) employer-owned"
  read -r -p "Choice [1/2]: " choice || choice=""
  case "$choice" in 1) type=family ;; 2) type=employer ;; esac
fi
case "$type" in
  family) private=(dotfile-matrix) ;;
  employer) private=(dotfile-matrix configgy-smalls scriptorium) ;;
  personal) die "Personal machines update their repos with git." ;;
  *) die "Unknown machine type '$type' (family or employer)." ;;
esac
# _trusted_review reads it.
export MACHINE_TYPE="$type"

## FETCH ##

failed=0
fetched=()

# No hooks and no background maintenance, so nothing else sees the token's
# environment; no prompts, so a refused token fails instead of asking for a login.
fetch() { # REPO [git options...]
  local repo="$1" dir="$REPOS_DIR/$1"
  shift
  if [[ ! -e "$dir/.git" ]]; then
    warn "$repo is not in $REPOS_DIR; skipped. setup-all.sh clones it."
    failed=1
  elif GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=false \
    git -C "$dir" -c core.hooksPath=/dev/null "$@" fetch --quiet --no-auto-gc origin; then
    fetched+=("$repo")
  else
    warn "Could not fetch $repo; skipped."
    failed=1
  fi
}

# Public, so it never needs the token.
fetch untapped -c credential.helper=

{ set +x; } 2>/dev/null # never trace the token
info "To update ${private[*]}, paste a short-lived GitHub token (Contents: read-only)."
info "How to create one: the README in $ROOT, \"Creating the PAT\"."
token=""
read -r -s -p "Token (input hidden, Enter to skip): " token || token=""
echo
if [[ -n "$token" ]]; then
  # The empty helper drops the system's osxkeychain, which would store the token.
  # The second one answers for github.com only and reads it from the environment.
  # shellcheck disable=SC2016  # expanded by git's shell, not here
  helper='!f() { test "$1" = get && printf "username=%s\npassword=%s\n" tsyche "$SKILLUP_TOKEN"; }; f'
  for repo in "${private[@]}"; do
    SKILLUP_TOKEN="$token" fetch "$repo" -c credential.helper= \
      -c "credential.https://github.com.helper=$helper"
  done
  unset token
  used_token=1
  info "Token cleared from this machine."
else
  used_token=""
  failed=1
  warn "No token; skipped ${private[*]}."
fi

## REVIEW AND UPDATE ##

declined=""
pending=() # "repo commit": exactly what is shown is what gets merged
for repo in ${fetched[@]+"${fetched[@]}"}; do
  dir="$REPOS_DIR/$repo"
  branch="$(git -C "$dir" symbolic-ref --quiet --short HEAD || true)"
  new="$(git -C "$dir" rev-parse --verify --quiet "refs/remotes/origin/$branch" || true)"
  if [[ -z "$branch" || -z "$new" ]]; then
    warn "$repo is not on a branch that GitHub has; skipped."
    failed=1
  elif git -C "$dir" merge-base --is-ancestor "$new" HEAD; then
    info "$repo: already up to date."
  elif ! git -C "$dir" merge-base --is-ancestor HEAD "$new"; then
    warn "$repo has commits of its own that GitHub doesn't; skipped. Nothing was changed."
    failed=1
  elif edits="$(git -C "$dir" status --porcelain --untracked-files=no)" && [[ -n "$edits" ]]; then
    warn "$repo has local edits; skipped. Undo or commit them, then run this again:"
    printf '%s\n' "$edits" >&2
    failed=1
  else
    echo
    info "$repo, new commits:"
    git -C "$dir" --no-pager log --oneline --no-decorate "HEAD..$new"
    git -C "$dir" --no-pager diff --stat HEAD "$new"
    info "Full changes: git -C $dir diff HEAD $new"
    pending+=("$repo $new")
  fi
done

if ((${#pending[@]})); then
  echo
  if [[ "$OSTYPE" != darwin* ]]; then
    info "On Linux the shell config loads straight from dotfile-matrix, so its changes apply at once."
  fi
  answer=""
  _drop_typed_ahead
  read -r -p "[update-repos] Update these repos? [y/N] " answer || echo
  if [[ "$answer" =~ ^[Yy]$ ]]; then
    for entry in "${pending[@]}"; do
      repo="${entry%% *}"
      if ! git -C "$REPOS_DIR/$repo" merge --quiet --ff-only "${entry#* }"; then
        warn "Could not update $repo."
        failed=1
        continue
      fi
      info "Updated $repo."
      case "$repo" in
        dotfile-matrix) info "New packages, links and scheduled jobs still need $ROOT/setup-all.sh." ;;
        configgy-smalls) info "App settings are not applied. To replace this machine's: $REPOS_DIR/configgy-smalls/sync.sh apply" ;;
      esac
    done
  else
    info "Repos not updated."
    for entry in "${pending[@]}"; do declined="$declined ${entry%% *}"; done
  fi
fi

## DONE ##

# Machines that declined the framework never got the alias from its installer.
_light_add_alias "$HOME/.zshrc.local" || warn "could not add the skillup alias."
# Also without the framework: shell config and jobs run from reviewed copies too.
_trusted_review any
[[ -z "$used_token" ]] || info "Revoke the token on GitHub now; nothing here needs it any more."
if [[ -n "$declined" ]]; then
  # Last, because "all copies up to date" from the review above hides it.
  warn "Downloaded but NOT installed:$declined. This machine still runs the old version. To install, run \`skillup --all\` again and answer y."
elif ((failed == 0)) && [[ -z "$TRUSTED_PENDING" ]]; then
  _skillup_stamp setup || warn "could not record this update; the reminder may show too early."
fi
((failed == 0))
