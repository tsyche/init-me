#!/bin/bash
# Install or update the agent framework (the agentrc-framework repo, filled by
# agentrc's export-framework.sh) on a family or employer machine, plus this
# person's own overlay repo. Personal machines run the full agentrc instead.
#
# Usage: framework-install.sh   (rerun to update; `skillup` runs it)
#
# In order:
#   1. clone or fetch the framework with a read-only deploy key; an update shows
#      the incoming commits and applies them only after a yes
#   2. set up the overlay: ~/.agentrc/.git with $HOME as worktree, tracking only
#      the allowlist in info/exclude; local-only, or cloned from another machine
#   3. install framework files: FAMILY_SKILLS plus everything else in the export.
#      Anything edited or deleted here is replaced only after a yes (backup kept)
#   4. migrate an old "light" install and the family baseline settings.json
#   5. build settings.json and Codex AGENTS.md (agent-config.sh absorb), commit
#      the overlay
#
# Env: MACHINE_TYPE (family|employer; else remembered or asked), FRAMEWORK_URL,
# FRAMEWORK_DIR, OVERLAY_URL (blank = local only; unset = ask).
# FRAMEWORK_SKIP_TRUSTED=1 skips the trusted-copies hint (tests, and setup-all.sh,
# which runs the review itself at the end).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FRAMEWORK_URL="${FRAMEWORK_URL:-git@github.com:tsyche/agentrc-framework.git}"
FRAMEWORK_DIR="${FRAMEWORK_DIR:-$HOME/.local/share/agentrc-framework}"
KEY="$HOME/.ssh/agentrc_framework"
KNOWN_HOSTS="$HOME/.ssh/agentrc_framework_known_hosts"
OVERLAY_GIT="$HOME/.agentrc/.git"
RECORD="$HOME/.agentrc/.framework-installed"
BACKUP="$HOME/.agentrc/backup/$(date +%Y%m%d-%H%M%S)"
LAST_BUILD="$HOME/.cache/agentrc/settings.last.json"

info() { echo "[framework] $*"; }
warn() { echo "[framework] WARNING: $*" >&2; }
die() { echo "[framework] ERROR: $*" >&2; exit 1; }
confirm() {
  local answer=""
  read -r -p "[framework] $1 [y/N] " answer || echo ""
  [[ "$answer" =~ ^[Yy]$ ]]
}
og() { git --git-dir="$OVERLAY_GIT" --work-tree="$HOME" -C "$HOME" "$@"; }
fw() { git -C "$FRAMEWORK_DIR" "$@"; }

# shellcheck source=scripts/agentrc-light.sh
source "$ROOT/scripts/agentrc-light.sh"

## MACHINE ##

if [[ -e "$OVERLAY_GIT" && "$(og config --get agentrc.role 2>/dev/null || true)" != overlay ]]; then
  die "$HOME/.agentrc holds a full agentrc checkout (a personal machine). Update it with git, not this script."
fi
type="${MACHINE_TYPE:-}"
stored=""
[[ ! -e "$OVERLAY_GIT" ]] || stored="$(og config --get agentrc.machineType || true)"
# Once employer, always employer: the remote guard below depends on it.
[[ -n "$type" && "$stored" != employer ]] || type="$stored"
if [[ -z "$type" ]]; then
  echo "Whose machine is this?  1) family/other person   2) employer-owned"
  read -r -p "Choice [1/2]: " choice || choice=""
  case "$choice" in 1) type=family ;; 2) type=employer ;; esac
fi
case "$type" in
  family | employer) ;;
  personal) die "Personal machines use the full agentrc (setup-all.sh), not the framework." ;;
  *) die "Unknown machine type '$type' (family or employer)." ;;
esac
command -v jq >/dev/null || die "jq is required (brew install jq)."

## 1. FRAMEWORK ##

case "$FRAMEWORK_URL" in
  git@* | ssh://*)
    mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
    if [[ ! -f "$KEY" ]]; then
      ssh-keygen -q -t ed25519 -N '' -C "agentrc-framework read-only deploy key" -f "$KEY"
      info "Created this machine's deploy key: $KEY"
    fi
    # GitHub's published host key, pinned: a first connection never trusts blindly.
    install -m 644 "$ROOT/config/github_known_hosts" "$KNOWN_HOSTS"
    export GIT_SSH_COMMAND="ssh -i '$KEY' -o IdentitiesOnly=yes -o UserKnownHostsFile='$KNOWN_HOSTS' -o StrictHostKeyChecking=yes"
    ;;
esac
export GIT_TERMINAL_PROMPT=0

reachable() { git ls-remote -q "$FRAMEWORK_URL" HEAD >/dev/null 2>&1; }
if ! reachable; then
  [[ -n "${GIT_SSH_COMMAND:-}" ]] || die "Could not reach $FRAMEWORK_URL."
  repo="${FRAMEWORK_URL#*:}"
  repo="${repo%.git}"
  echo ""
  echo "This machine's key can't read the framework repo yet. The repo owner adds it:"
  echo "  https://github.com/$repo/settings/keys/new"
  echo "  Title: $(hostname -s 2>/dev/null || echo this-machine)   Allow write access: leave OFF"
  echo "  Key:   $(cat "$KEY.pub")"
  for _ in 1 2 3; do
    read -r -p "Press Enter once it is added (q to stop): " answer || answer=q
    [[ "$answer" != q ]] || die "Stopped. Nothing installed."
    reachable && break
    warn "Still no access."
  done
  reachable || die "Could not read $FRAMEWORK_URL with $KEY."
fi

if [[ ! -d "$FRAMEWORK_DIR/.git" ]]; then
  [[ ! -e "$FRAMEWORK_DIR" ]] || die "$FRAMEWORK_DIR exists but is not a git clone; move it away first."
  mkdir -p "$(dirname "$FRAMEWORK_DIR")"
  git clone -q "$FRAMEWORK_URL" "$FRAMEWORK_DIR"
  [[ -z "${GIT_SSH_COMMAND:-}" ]] || fw config core.sshCommand "$GIT_SSH_COMMAND"
  info "Framework: $(fw log -1 --format='%h %s (%cr)')"
else
  [[ -z "$(fw status --porcelain)" ]] ||
    die "$FRAMEWORK_DIR has local changes. It is a read-only copy: run 'git -C $FRAMEWORK_DIR status', then discard them."
  fw fetch -q origin
  incoming="$(fw log --oneline 'HEAD..@{u}')"
  if [[ -n "$incoming" ]]; then
    info "Incoming framework changes:"
    printf '%s\n' "$incoming"
    fw diff --stat 'HEAD...@{u}' | tail -1
    confirm "Apply them?" || { info "Not applied. Nothing changed."; exit 0; }
    fw merge -q --ff-only '@{u}'
  else
    info "Framework up to date ($(fw log -1 --format='%h %cr'))."
  fi
fi

## 2. OVERLAY ##

if [[ ! -e "$OVERLAY_GIT" ]]; then
  if [[ -z "${OVERLAY_URL+set}" ]]; then
    read -r -p "[framework] Overlay repo URL from another machine of yours (blank = start a local one): " OVERLAY_URL || OVERLAY_URL=""
  fi
  mkdir -p "$HOME/.agentrc"
  if [[ -n "$OVERLAY_URL" ]]; then
    overlay_url_allowed "$OVERLAY_URL" "$type" ||
      die "Employer machine: refusing $OVERLAY_URL (the framework owner's GitHub). Work data must not go there."
    tmp_overlay="$(mktemp -d)"
    git clone -q --no-checkout "$OVERLAY_URL" "$tmp_overlay/o" || die "Could not clone $OVERLAY_URL."
    mv "$tmp_overlay/o/.git" "$OVERLAY_GIT"
    rm -rf "$tmp_overlay"
    og config core.bare false
    og config core.worktree "$HOME"
    og read-tree HEAD
    # Bring down what this machine lacks; never overwrite a local file.
    while IFS= read -r -d '' p; do
      if [[ ! -e "$HOME/$p" && ! -L "$HOME/$p" ]]; then
        og checkout -- "$p"
      elif ! og diff --quiet -- "$p"; then
        warn "kept this machine's $p (differs from the overlay repo; see: git --git-dir=$OVERLAY_GIT diff)"
      fi
    done < <(og ls-files -z)
    info "Overlay cloned from $OVERLAY_URL."
  else
    git --git-dir="$OVERLAY_GIT" --work-tree="$HOME" init -q
    og config core.worktree "$HOME"
    info "Started a local overlay repo at $OVERLAY_GIT (no remote; see scripts/overlay-remote.sh)."
  fi
  og config agentrc.role overlay
  og config agentrc.machineType "$type"
fi
if origin="$(og remote get-url origin 2>/dev/null)" && ! overlay_url_allowed "$origin" "$type"; then
  die "Employer machine with an overlay remote on the framework owner's GitHub ($origin). Remove it: git --git-dir=$OVERLAY_GIT remote remove origin"
fi
mkdir -p "$OVERLAY_GIT/info"
cat >"$OVERLAY_GIT/info/exclude" <<'EOF'
# Written by init-me's framework-install.sh on every run: the overlay tracks
# only this person's own files. Everything else in $HOME is ignored.
/*
!/.claude/
/.claude/*
!/.claude/CLAUDE.personal.md
!/.claude/settings.personal.json
!/.claude/TOOLS.md
!/.claude/plans/
!/.claude/projects/
/.claude/projects/*/*
!/.claude/projects/*/memory/
.DS_Store
EOF

## 3-4. FILES ##

# _fw_hash ROOT ITEM — content hash of ROOT/ITEM (a file, link or folder),
# counting executable bits and link targets, ignoring per-person files.
_fw_hash() {
  (
    cd "$1" || exit 1
    find "$2" \( -type f -o -type l \) ! -name .DS_Store ! -path '*/__pycache__/*' | LC_ALL=C sort |
      while IFS= read -r f; do
        for x in "${FAMILY_SKILL_EXCLUDES[@]}"; do [[ "$f" != ".claude/skills/$x" ]] || continue 2; done
        if [[ -L "$f" ]]; then
          printf 'link %s %s\n' "$(readlink "$f")" "$f"
        else
          printf '%s %s %s\n' "$(git hash-object --no-filters "$f")" "$([[ -x "$f" ]] && echo x || echo -)" "$f"
        fi
      done | git hash-object --stdin
  )
}
recorded() { [[ ! -f "$RECORD" ]] || awk -v i="$1" '$2 == i { print $1 }' "$RECORD"; }
record() { # ITEM [HASH] — set, or with no hash drop, the record
  {
    [[ ! -f "$RECORD" ]] || awk -v i="$1" '$2 != i' "$RECORD"
    [[ -z "${2:-}" ]] || echo "$2 $1"
  } >"$RECORD.tmp" && mv "$RECORD.tmp" "$RECORD"
}
exists() { [[ -e "$1" || -L "$1" ]]; }
to_backup() { # ITEM — move $HOME/ITEM into the backup
  mkdir -p "$(dirname "$BACKUP/$1")" && mv "$HOME/$1" "$BACKUP/$1"
}

# Framework items: the shipped skills, then every other file or link, except
# root files and git metadata the export carries.
units=()
for s in "${FAMILY_SKILLS[@]}"; do
  if exists "$FRAMEWORK_DIR/.claude/skills/$s"; then units+=(".claude/skills/$s"); else warn ".claude/skills/$s is not in the framework, skipped."; fi
done
while IFS= read -r -d '' p; do
  p="${p#./}"
  case "$p" in
    .claude/skills/* | */.gitignore | */.gitattributes) continue ;;
    */*) units+=("$p") ;;
  esac
done < <(cd "$FRAMEWORK_DIR" && find . -path ./.git -prune -o \( -type f -o -type l \) -print0)

# An old light install recorded skills/X and scripts/X under ~/.claude.
light_record="$HOME/.claude/$LIGHT_RECORD"
light_was() { # UNIT NOW — print what counts as the recorded hash
  local li rec
  case "$1" in
    .claude/skills/* | .claude/scripts/*) li="${1#.claude/}" ;;
    *) return 0 ;;
  esac
  rec="$(_light_recorded "$HOME/.claude" "$li")"
  [[ -n "$rec" ]] || return 0
  if [[ "$(_light_hash "$HOME/.claude" "$li")" == "$rec" ]]; then echo "$2"; else echo edited-since-light-install; fi
}

# A CLAUDE.md of the owner's own becomes their personal file, which the
# framework's CLAUDE.md imports: nothing is lost and nothing needs a prompt.
if [[ -f "$HOME/.claude/CLAUDE.md" && ! -e "$HOME/.claude/CLAUDE.personal.md" && -z "$(recorded .claude/CLAUDE.md)" ]] &&
  ! cmp -s "$HOME/.claude/CLAUDE.md" "$FRAMEWORK_DIR/.claude/CLAUDE.md"; then
  mv "$HOME/.claude/CLAUDE.md" "$HOME/.claude/CLAUDE.personal.md"
  info "Moved your ~/.claude/CLAUDE.md to CLAUDE.personal.md; the framework's CLAUDE.md loads it."
fi

replace() { # ITEM KEEP_BACKUP
  local item="$1" keep="$2" x
  if exists "$HOME/$item"; then to_backup "$item" || return 1; fi
  mkdir -p "$(dirname "$HOME/$item")"
  if ! cp -a "$FRAMEWORK_DIR/$item" "$HOME/$item"; then
    rm -rf "${HOME:?}/$item"
    ! exists "$BACKUP/$item" || mv "$BACKUP/$item" "$HOME/$item"
    return 1
  fi
  # Per-person files a skill wrote on this machine stay.
  for x in "${FAMILY_SKILL_EXCLUDES[@]}"; do
    [[ ".claude/skills/$x" == "$item"/* && -f "$BACKUP/.claude/skills/$x" ]] || continue
    mkdir -p "$(dirname "$HOME/.claude/skills/$x")"
    cp -a "$BACKUP/.claude/skills/$x" "$HOME/.claude/skills/$x" || { keep=1; warn "could not carry over $x; it is in $BACKUP."; }
  done
  [[ -n "$keep" ]] || rm -rf "${BACKUP:?}/$item"
}

updated=0 added=0 current=0 kept=0 removed=0 failed=0
for item in "${units[@]}"; do
  new="$(_fw_hash "$FRAMEWORK_DIR" "$item")"
  was="$(recorded "$item")"
  keep_backup=""
  if exists "$HOME/$item"; then
    now="$(_fw_hash "$HOME" "$item")"
    [[ -n "$was" ]] || was="$(light_was "$item" "$now")"
    if [[ "$now" == "$new" ]]; then
      record "$item" "$new"
      current=$((current + 1))
      continue
    fi
    if [[ "$now" != "$was" ]]; then
      if [[ "$new" == "$was" ]]; then
        info "Kept your edited $item (no newer version)."
        kept=$((kept + 1))
        continue
      fi
      if [[ -n "$was" ]]; then warn "$item was edited on this machine."; else warn "$item already exists here and differs from the framework's."; fi
      if ! confirm "Replace it with the framework's version? A backup is kept."; then
        kept=$((kept + 1))
        continue
      fi
      keep_backup=1
    fi
    verb=updated
  elif [[ -n "$was" ]]; then
    if [[ "$new" == "$was" ]] || ! confirm "$item was deleted on this machine and has a new version. Install it again?"; then
      kept=$((kept + 1))
      continue
    fi
    verb=added
  else
    verb=added
  fi
  if replace "$item" "$keep_backup" && record "$item" "$new"; then
    [[ "$verb" == added ]] && added=$((added + 1)) || updated=$((updated + 1))
    [[ "$verb" == added && -z "$was" ]] || info "$verb: $item"
  else
    warn "$item could not be installed."
    failed=$((failed + 1))
  fi
done

# Items the framework dropped: remove this machine's copy only if unedited.
if [[ -f "$RECORD" ]]; then
  unit_list="$(printf '%s\n' "${units[@]}")"
  while read -r hash item; do
    grep -qxF -- "$item" <<<"$unit_list" && continue
    if exists "$HOME/$item" && [[ "$(_fw_hash "$HOME" "$item")" == "$hash" ]]; then
      rm -rf "${HOME:?}/$item"
      info "removed: $item (no longer in the framework)"
      removed=$((removed + 1))
    elif exists "$HOME/$item"; then
      warn "$item is no longer in the framework; kept your edited copy."
    fi
    record "$item"
  done < <(cat "$RECORD")
fi

## 5. SETTINGS AND OVERLAY COMMIT ##

live="$HOME/.claude/settings.json"
if [[ -f "$live" && ! -L "$live" && ! -e "$LAST_BUILD" ]]; then
  if grep -qxF "$(git hash-object --no-filters "$live")" "$ROOT/config/family-claude-settings.shipped"; then
    to_backup .claude/settings.json
    info "Replaced the old family baseline settings.json (unchanged since setup; copy in $BACKUP)."
  else
    info "Keeping this machine's own settings.json entries in settings.personal.json."
  fi
fi
if [[ -f "$HOME/.codex/AGENTS.md" && ! -e "$LAST_BUILD" ]]; then
  to_backup .codex/AGENTS.md
  warn "Moved your ~/.codex/AGENTS.md to $BACKUP; put anything personal from it into ~/.claude/CLAUDE.personal.md."
fi
if [[ ! -e "$HOME/.claude/CLAUDE.personal.md" && -f "$FRAMEWORK_DIR/.claude/CLAUDE.personal.example.md" ]]; then
  cp "$FRAMEWORK_DIR/.claude/CLAUDE.personal.example.md" "$HOME/.claude/CLAUDE.personal.md"
  info "Started ~/.claude/CLAUDE.personal.md from the framework's example: add your own voice and rules there."
elif [[ ! -e "$HOME/.claude/CLAUDE.personal.md" ]]; then
  cat >"$HOME/.claude/CLAUDE.personal.md" <<'EOF'
<!-- Your own instructions for Claude Code and Codex go here (name, preferences,
     folders to stay out of). The framework's CLAUDE.md loads this file, and
     framework updates never touch it. -->
EOF
fi
rc=0
"$FRAMEWORK_DIR/.agentrc/scripts/agent-config.sh" absorb || rc=$?
case "$rc" in
  0) ;;
  3) warn "settings.json lost framework entries here; kept as is. To restore them: ~/.agentrc/scripts/agent-config.sh absorb --force" ;;
  *) warn "agent-config.sh failed (exit $rc); settings.json was not rebuilt."; failed=$((failed + 1)) ;;
esac

if [[ -f "$light_record" ]]; then
  mkdir -p "$BACKUP/.claude" && mv "$light_record" "$BACKUP/.claude/"
  info "Migrated the old skills-only install."
fi

ident=()
[[ -n "$(og config --get user.name || true)" ]] || ident=(-c "user.name=$(id -un)" -c "user.email=$(id -un)@localhost")
og add -A
if ! og diff --cached --quiet; then
  og ${ident[@]+"${ident[@]}"} commit -q -m "Framework install $(fw log -1 --format=%h)"
  info "Committed your overlay files ($(og rev-parse --short HEAD))."
fi

## DONE ##

if [[ -d "$BACKUP" ]]; then
  find "$BACKUP" -depth -type d -empty -delete
  [[ ! -d "$BACKUP" ]] || info "Previous versions: $BACKUP"
fi
_light_add_alias "$HOME/.zshrc.local" || warn "could not add the skillup alias."
info "$updated updated, $added added, $removed removed, $current already current, $kept left as they are, $failed failed."
if [[ "${FRAMEWORK_SKIP_TRUSTED:-}" != 1 ]]; then
  ti="$HOME/.local/libexec/agent-trusted/trusted-install.sh"
  [[ -x "$ti" ]] || ti="$HOME/Repos/dotfile-matrix/scripts/trusted-install.sh"
  if [[ -x "$ti" ]] && ! "$ti" --check >/dev/null 2>&1; then
    info "Hooks run reviewed copies of these scripts. Review and install them: $ti"
  fi
fi
info "Restart Claude Code and Codex to load the changes."
((failed == 0))
