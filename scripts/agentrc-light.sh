#!/bin/bash
# Sourced by init.sh and setup-all.sh: the ONE place that decides what a
# family/other-person machine gets from agentrc, plus its baseline Claude
# Code settings (agentrc's own settings.json is personal and never ships
# there). Never copy skills/ or
# scripts/ wholesale anywhere else; a second, unfiltered copy in setup-all.sh
# undid this allowlist in a VM test on 2026-12-20.
# shellcheck disable=SC2034  # arrays are used by the sourcing scripts' tests

# Family/other-person machines get ONLY these agentrc skills/scripts, never a
# wholesale copy: agentrc also holds job-search skills, trackers and project
# state that must not land on someone else's disk. Add a name here to ship it.
FAMILY_SKILLS=(
  audit-docs audit-workflow commit-message consolidate-docs find-skills
  investigate-first lean-build make-to-just pr-summary safe-refactor
  surgical-patch verify-and-stop
  caveman caveman-commit caveman-compress caveman-explore caveman-help
  caveman-review cavecrew
)
FAMILY_SCRIPTS=(
  audit-check.sh audit-last.sh record-audit.sh caveman-trim.sh
)

# _install_agentrc_light SRC DEST — copy only allowlisted skills/scripts from
# a throwaway agentrc clone. Names missing from the clone are reported and
# skipped; a failed copy returns 1 so the caller can warn (never a silent
# half-install).
_install_agentrc_light() {
  local src="$1" dest="$2" item rc=0
  [[ -d "$src/.claude" ]] && src="$src/.claude"
  mkdir -p "$dest/skills" "$dest/scripts"
  for item in "${FAMILY_SKILLS[@]}"; do
    if [[ -d "$src/skills/$item" ]]; then
      cp -a "$src/skills/$item" "$dest/skills/" || rc=1
    else
      echo "WARNING: skills/$item not found in agentrc — skipped."
    fi
  done
  for item in "${FAMILY_SCRIPTS[@]}"; do
    if [[ -f "$src/scripts/$item" ]]; then
      cp -a "$src/scripts/$item" "$dest/scripts/" || rc=1
    else
      echo "WARNING: scripts/$item not found in agentrc — skipped."
    fi
  done
  return "$rc"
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
