#!/bin/bash
# Sourced by setup-all.sh and scripts/framework-install.sh: the ONE place that
# decides what a family/other-person machine gets from agentrc, plus its
# baseline Claude Code settings (agentrc's own settings.json is personal and
# never ships there). Never copy skills/ or scripts/ wholesale anywhere else; a
# second, unfiltered copy in setup-all.sh undid this allowlist in a VM test on
# 2026-12-20.
# shellcheck disable=SC2034  # arrays are used by the sourcing scripts' tests

# Family/other-person machines get ONLY these agentrc skills/scripts, never a
# wholesale copy: agentrc also holds job-search skills, trackers and project
# state that must not land on someone else's disk. Add a name here to ship it.
FAMILY_SKILLS=(
  audit-docs audit-workflow commit-message consolidate-docs find-skills
  investigate-first lean-build make-to-just pr-summary safe-refactor
  surgical-patch system-cleanup verify-and-stop
  audit-code audit-plans audit-roadmap audit-tests audit-usability audit-ux-e2e
  drift-check generate-gtg handoff-prompt init-repo migration next-up plan-up
  pr-comments-resolve
  caveman caveman-commit caveman-compress caveman-explore caveman-help
  caveman-review cavecrew
  model-tiers.toml # not a skill: read by check-skill-model.py
)
# Per-person data inside a shipped skill (names private repos). The skills treat
# a missing file as empty. Keep in step with agentrc's framework.manifest.
FAMILY_SKILL_EXCLUDES=(
  audit-plans/references/accepted-findings.md
  audit-plans/references/watch-list.md
)
FAMILY_SCRIPTS=(
  audit-check.sh audit-last.sh record-audit.sh caveman-trim.sh
  check-skill-model.py
)

# What the old skills-only ("light") install copied, one "hash item" line each,
# so framework-install.sh can migrate it, telling a locally edited skill from
# one that is merely old.
LIGHT_RECORD=".agentrc-light-installed"

# _light_hash ROOT ITEM — content hash of ROOT/ITEM (e.g. skills/commit-message),
# ignoring per-person files and OS/Python litter. git, because shasum and
# sha256sum differ between macOS and Linux.
_light_hash() {
  local f x
  (
    cd "$1" || exit 1
    find "$2" \( -type f -o -type l \) ! -name .DS_Store ! -path '*/__pycache__/*' | LC_ALL=C sort |
      while IFS= read -r f; do
        for x in "${FAMILY_SKILL_EXCLUDES[@]}"; do [[ "$f" != "skills/$x" ]] || continue 2; done
        printf '%s %s\n' "$(git hash-object --no-filters "$f")" "$f"
      done | git hash-object --stdin
  )
}

# _light_recorded DEST ITEM — print the recorded hash, or nothing.
_light_recorded() {
  [[ ! -f "$1/$LIGHT_RECORD" ]] || awk -v i="$2" '$2 == i { print $1 }' "$1/$LIGHT_RECORD"
}

# _light_record DEST ITEM HASH — set the recorded hash.
_light_record() {
  local file="$1/$LIGHT_RECORD"
  {
    [[ ! -f "$file" ]] || awk -v i="$2" '$2 != i' "$file"
    echo "$3 $2"
  } > "$file.tmp" && mv "$file.tmp" "$file"
}

# _light_check_helpers DEST — a shipped skill that calls an unshipped script
# breaks only when it is used, so say so now.
_light_check_helpers() {
  local ref
  while IFS= read -r ref; do
    [[ -e "$1/scripts/$ref" ]] || echo "WARNING: an installed skill needs scripts/$ref — add it to FAMILY_SCRIPTS."
  done < <(grep -rhoE '\.claude/scripts/[A-Za-z0-9_-]+\.(sh|py)' "$1/skills" 2>/dev/null | sed 's|.*/||' | sort -u)
}

# _install_agentrc_light SRC DEST — copy only allowlisted skills/scripts from
# a throwaway agentrc clone. Names missing from the clone are reported and
# skipped; a failed copy returns 1 so the caller can warn (never a silent
# half-install).
# Setup no longer calls it: it is the old install that framework-install.sh
# migrates, kept so the tests can build such a machine.
_install_agentrc_light() {
  local src="$1" dest="$2" item rc=0
  [[ -d "$src/.claude" ]] && src="$src/.claude"
  mkdir -p "$dest/skills" "$dest/scripts"
  for item in "${FAMILY_SKILLS[@]}"; do
    if [[ -e "$src/skills/$item" ]]; then
      { cp -a "$src/skills/$item" "$dest/skills/" &&
        _light_record "$dest" "skills/$item" "$(_light_hash "$src" "skills/$item")"; } || rc=1
    else
      echo "WARNING: skills/$item not found in agentrc — skipped."
    fi
  done
  for item in "${FAMILY_SKILL_EXCLUDES[@]}"; do
    # Only remove what this copy brought in, never the owner's own file.
    [[ ! -e "$dest/skills/$item" ]] || ! cmp -s "$src/skills/$item" "$dest/skills/$item" || rm -f "$dest/skills/$item" || rc=1
  done
  for item in "${FAMILY_SCRIPTS[@]}"; do
    if [[ -f "$src/scripts/$item" ]]; then
      { cp -a "$src/scripts/$item" "$dest/scripts/" &&
        _light_record "$dest" "scripts/$item" "$(_light_hash "$src" "scripts/$item")"; } || rc=1
    else
      echo "WARNING: scripts/$item not found in agentrc — skipped."
    fi
  done
  _light_check_helpers "$dest"
  return "$rc"
}

# _light_add_alias FILE — add the `skillup` alias to ~/.zshrc.local: it is per
# machine, `helpme` reads it, and family machines can't pull dotfile-matrix.
# Skipped if FILE is missing: creating it would stop bootstrap.sh from
# installing its template.
_light_add_alias() {
  [[ -f "$1" ]] || return 0
  ! grep -qE '^[[:space:]]*(alias skillup=|skillup\(\))' "$1" || return 0
  cat >> "$1" <<'ALIAS' || return 1

# help: skillup: update the agent framework (shared Claude/Codex skills and settings) on this machine
alias skillup='git -C ~/Repos/init-me pull --ff-only && ~/Repos/init-me/update-skills.sh'
ALIAS
  echo "Added the skillup alias to $1 (open a new terminal to use it)."
}

# _install_family_claude_settings SRC DEST — install the family baseline
# Claude Code settings (config/family-claude-settings.json) unless DEST
# already exists. Never overwrites: a settings.json already there is the
# machine owner's, and replacing it would drop their own rules.
_install_family_claude_settings() {
  local src="$1" dest="$2"
  if [[ -e "$dest" || -L "$dest" ]]; then
    echo "Keeping existing $dest (family baseline not installed)."
    return 0
  fi
  mkdir -p "$(dirname "$dest")" &&
    install -m 600 "$src" "$dest" &&
    echo "Installed family baseline Claude Code settings to $dest."
}

# _framework_ask — on family and employer machines, ask once whether to install
# the agent framework. The answer goes in AGENTRC_FRAMEWORK (yes|no) for
# _framework_setup. A preset answer or an installed framework is not asked about.
_framework_ask() {
  [[ -z "${AGENTRC_FRAMEWORK:-}" ]] || return 0
  local answer=""
  if [[ -e "$HOME/.agentrc/.framework-installed" ]]; then
    AGENTRC_FRAMEWORK=yes
  else
    read -r -p "Install the agent framework (shared Claude/Codex skills and settings)? [y/N] " answer || answer=""
    if [[ "$answer" =~ ^[Yy]$ ]]; then AGENTRC_FRAMEWORK=yes; else AGENTRC_FRAMEWORK=no; fi
  fi
  export AGENTRC_FRAMEWORK
}

# _framework_setup ROOT — run after bootstrap.sh (the installer needs jq): install
# or update the framework if chosen. A family machine left without it, whether
# declined or failed, gets the baseline settings.json instead.
_framework_setup() {
  local root="$1" rc=0
  if [[ "${AGENTRC_FRAMEWORK:-no}" == yes ]]; then
    # setup-all.sh runs the trusted-copies review itself, last (_trusted_review).
    FRAMEWORK_SKIP_TRUSTED=1 MACHINE_TYPE="$MACHINE_TYPE" "$root/scripts/framework-install.sh" || rc=$?
  fi
  if [[ "$MACHINE_TYPE" == family && ! -e "$HOME/.agentrc/.framework-installed" ]]; then
    _install_family_claude_settings "$root/config/family-claude-settings.json" "$HOME/.claude/settings.json" || rc=1
  fi
  return "$rc"
}

# _link_agents_skills AGENTRC_DEST — link ~/.agents/skills to its skills dir,
# where non-Claude tools following the agentskills.io SKILL.md format look.
# Runs after the framework install: before it, framework machines have no skills
# yet and never got the link (VM test 2026-12-21).
# shellcheck disable=SC2088  # literal ~ in messages
_link_agents_skills() {
  local dest="$1"
  if [[ -L "$HOME/.agents/skills" ]]; then
    info "~/.agents/skills already symlinked, skipping"
  elif [[ -e "$HOME/.agents/skills" ]]; then
    warn "~/.agents/skills exists but is not a symlink — skipping to avoid overwriting"
  elif [[ -d "$dest/skills" ]]; then
    info "Symlinking ~/.agents/skills → $dest/skills..."
    mkdir -p "$HOME/.agents"
    ln -s "$dest/skills" "$HOME/.agents/skills"
  else
    info "~/.agents/skills (no $dest/skills, skipping)"
  fi
}

# _trusted_review — setup-all.sh's last step on framework machines: bootstrap
# installed the trusted copies before the framework existed, so its hook
# scripts are stale now. Shows the review, applies its token on a yes, and
# otherwise ends with the command to run later.
_trusted_review() {
  [[ "${MACHINE_TYPE:-}" == family || "${MACHINE_TYPE:-}" == employer ]] || return 0
  [[ -e "$HOME/.agentrc/.framework-installed" ]] || return 0
  local ti="$HOME/.local/libexec/agent-trusted/trusted-install.sh" review rc=0 token answer=""
  [[ -x "$ti" ]] || ti="$HOME/Repos/dotfile-matrix/scripts/trusted-install.sh"
  [[ -x "$ti" ]] || return 0
  info ""
  info "Trusted copies: hooks run reviewed, read-only copies of their scripts."
  # `|| exit` inside: bash 3.2 runs setup-all's ERR trap in a command
  # substitution, so a bare failing "$ti" printed "ERROR: died" (VM 2026-12-22).
  review="$("$ti" 2>&1 || exit $?)" || rc=$?
  printf '%s\n' "$review"
  ((rc != 0)) || return 0
  token="$(printf '%s\n' "$review" | sed -n 's/.*--apply \([0-9a-f]\{12\}\)$/\1/p' | tail -1)"
  if [[ -n "$token" ]]; then
    read -r -p "Install these reviewed copies? [y/N] " answer || answer=""
    if [[ "$answer" =~ ^[Yy]$ ]] && "$ti" --apply "$token"; then
      info "Trusted copies installed."
      return 0
    fi
  fi
  warn "Trusted copies not installed."
  info "Review and install later: $ti"
}

# overlay_url_allowed URL MACHINE_TYPE — an employer machine's overlay must
# never point at the framework owner's GitHub: work data would reach a personal
# remote. Matches the owner in any URL form (scp-style, https, userinfo).
OWNER_GITHUB="tsyche"
overlay_url_allowed() {
  [[ "$2" == employer ]] || return 0
  ! printf '%s\n' "$1" | grep -qiE "(^|[:/@])${OWNER_GITHUB}[/@]"
}
