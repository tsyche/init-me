#!/bin/bash
# Refresh the allowlisted Claude skills/scripts on a family machine, without
# re-running the full setup. Pull init-me first: the allowlist lives there.
#
# Usage:
#   skillup   (alias in ~/.zshrc.local, added by setup or by this script), or:
#   git -C ~/Repos/init-me pull --ff-only && ~/Repos/init-me/update-skills.sh
#
# Anything edited or deleted on this machine is only replaced after a yes, and
# edited copies are backed up first.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
DEST="$HOME/.claude"
AGENTRC_URL="${AGENTRC_URL:-https://tsyche@github.com/tsyche/agentrc.git}" # overridden by tests
BACKUP="$DEST/skills-backup/$(date +%Y%m%d-%H%M%S)"

info() { echo "[update-skills] $*"; }
warn() { echo "[update-skills] WARNING: $*" >&2; }
die()  { echo "[update-skills] ERROR: $*" >&2; exit 1; }

# shellcheck source=scripts/agentrc-light.sh
source "$ROOT/scripts/agentrc-light.sh"

ITEMS=()
for i in "${FAMILY_SKILLS[@]}"; do ITEMS+=("skills/$i"); done
for i in "${FAMILY_SCRIPTS[@]}"; do ITEMS+=("scripts/$i"); done

## CHECKS ##

# On a personal machine ~/.claude is agentrc's own worktree: update it with git.
[[ ! -e "$HOME/.agentrc/.git" && ! -e "$DEST/.git" ]] ||
  die "This machine has a full agentrc checkout. Use git to update it, not this script."

# Refresh only: employer machines, and owners who said no, must not get skills.
installed=""
for item in "${ITEMS[@]}"; do [[ ! -e "$DEST/$item" ]] || installed=1; done
[[ -n "$installed" || -f "$DEST/$LIGHT_RECORD" ]] ||
  die "The skills were never installed here. Run setup-all.sh to choose them."

## DOWNLOAD ##

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# The token goes only into git's environment for this one clone: never on disk,
# in the arguments, or (tracing off from here) in a `bash -x` log.
{ set +x; } 2>/dev/null
token="${GITHUB_TOKEN:-}"
if [[ -z "$token" ]]; then
  echo "Paste a GitHub token (fine-grained, Contents: Read-only, agentrc only; input hidden)."
  read -r -s -p "PAT: " token || token=""
  echo ""
fi
[[ -n "$token" ]] || die "No token entered."
# The empty helper first drops macOS's osxkeychain, which would save the token.
# shellcheck disable=SC2016  # expanded by the helper, not here
UPDATE_TOKEN="$token" GIT_TERMINAL_PROMPT=0 git \
  -c credential.helper= \
  -c credential.helper='!f() { test "$1" = get && printf "username=tsyche\npassword=%s\n" "$UPDATE_TOKEN"; }; f' \
  clone --quiet --depth=1 "$AGENTRC_URL" "$TMP/agentrc" ||
  die "Could not download agentrc. Check that the token is valid and includes the agentrc repository."
unset token

SRC="$TMP/agentrc/.claude"
[[ -d "$SRC/skills" ]] || die "Unexpected agentrc layout: no .claude/skills."
# Private to the repo owner; must never reach this machine.
for x in "${FAMILY_SKILL_EXCLUDES[@]}"; do rm -f "$SRC/skills/$x"; done

## UPDATE ##

# replace ITEM KEEP_BACKUP — swap in the new version; put the old one back if
# the copy fails, so a skill is never left half-updated.
replace() {
  local item="$1" keep="$2" x
  if [[ -e "$DEST/$item" ]]; then
    mkdir -p "$(dirname "$BACKUP/$item")"
    mv "$DEST/$item" "$BACKUP/$item" || return 1
  fi
  if ! cp -a "$SRC/$item" "$DEST/$item"; then
    rm -rf "${DEST:?}/$item"
    [[ ! -e "$BACKUP/$item" ]] || mv "$BACKUP/$item" "$DEST/$item"
    return 1
  fi
  # Per-person files the skill wrote on this machine stay.
  for x in "${FAMILY_SKILL_EXCLUDES[@]}"; do
    [[ "skills/$x" == "$item"/* && -f "$BACKUP/skills/$x" ]] || continue
    mkdir -p "$(dirname "$DEST/skills/$x")"
    cp -a "$BACKUP/skills/$x" "$DEST/skills/$x" || { keep=1; warn "could not carry over $x; it is in $BACKUP."; }
  done
  [[ -n "$keep" ]] || rm -rf "${BACKUP:?}/$item"
}

confirm() {
  local answer=""
  read -r -p "[update-skills] $1 [y/N] " answer || echo ""
  [[ "$answer" =~ ^[Yy]$ ]]
}

mkdir -p "$DEST/skills" "$DEST/scripts"
updated=0 added=0 current=0 kept=0 failed=0
for item in "${ITEMS[@]}"; do
  if [[ ! -e "$SRC/$item" ]]; then
    warn "$item not found in agentrc, skipped."
    continue
  fi
  new="$(_light_hash "$SRC" "$item")"
  was="$(_light_recorded "$DEST" "$item")"
  keep_backup=""

  if [[ -e "$DEST/$item" ]]; then
    now="$(_light_hash "$DEST" "$item")"
    if [[ "$now" == "$new" ]]; then
      _light_record "$DEST" "$item" "$new"
      current=$((current + 1))
      continue
    fi
    if [[ "$now" != "$was" ]]; then
      # Edited here. Nothing to offer if agentrc's copy hasn't moved.
      if [[ "$new" == "$was" ]]; then
        info "Kept your edited $item (no newer version)."
        kept=$((kept + 1))
        continue
      fi
      if [[ -n "$was" ]]; then
        warn "$item was edited on this machine."
      else
        warn "$item differs and may have been edited here (no install record)."
      fi
      if ! confirm "Replace it with the new version? A backup is kept."; then
        kept=$((kept + 1))
        continue
      fi
      keep_backup=1
    fi
    verb=updated
  elif [[ -n "$was" ]]; then
    # Deleted here on purpose, as far as we know. Ask only about a new version.
    if [[ "$new" == "$was" ]] || ! confirm "$item was deleted on this machine and has a new version. Install it again?"; then
      kept=$((kept + 1))
      continue
    fi
    verb=added
  else
    verb=added
  fi

  if replace "$item" "$keep_backup" && _light_record "$DEST" "$item" "$new"; then
    info "$verb: $item"
    if [[ "$verb" == added ]]; then added=$((added + 1)); else updated=$((updated + 1)); fi
  else
    warn "$item could not be updated."
    failed=$((failed + 1))
  fi
done

## DONE ##

if [[ -d "$BACKUP" ]]; then
  find "$BACKUP" -depth -type d -empty -delete
  [[ ! -d "$BACKUP" ]] || info "Your previous versions: $BACKUP"
  rmdir "$DEST/skills-backup" 2>/dev/null || true
fi
_light_check_helpers "$DEST"
_light_add_alias "$HOME/.zshrc.local" || warn "could not add the skillup alias."
info "$updated updated, $added added, $current already current, $kept left as they are, $failed failed."
info "Revoke the token on GitHub now. Restart Claude Code to load the changes."
(( failed == 0 ))
