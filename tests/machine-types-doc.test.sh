#!/bin/bash
# docs/MACHINE_TYPES.md must list exactly the skills each machine type gets, so
# the doc can't drift when a skill is added, moved or removed.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=scripts/agentrc-light.sh
source "$ROOT/scripts/agentrc-light.sh"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

check() { # MARKER SKILL... — the names between the MARKER comments are these
  local marker="$1"
  shift
  printf '%s\n' "$@" | grep -v '\.toml$' | sort >"$T/script"
  # shellcheck disable=SC2016  # literal backticks
  sed -n "/<!-- $marker:start -->/,/<!-- $marker:end -->/p" "$ROOT/docs/MACHINE_TYPES.md" |
    grep -o '`[^`]*`' | tr -d '`' | sort >"$T/doc" || true
  diff "$T/script" "$T/doc" >&2 || {
    echo "FAIL: docs/MACHINE_TYPES.md, section $marker, differs from scripts/agentrc-light.sh (< script, > doc)" >&2
    exit 1
  }
}
check shared-skills "${SHARED_SKILLS[@]}"
check family-only-skills "${FAMILY_ONLY_SKILLS[@]}"
check unshipped-skills "${UNSHIPPED_SKILLS[@]}"

# Optional skills: one table row per group, with both defaults.
says() { case "$1" in yes) echo "Asked, default Yes" ;; no) echo "Asked, default No" ;; *) echo Never ;; esac; }
table="$(sed -n '/<!-- optional-skills:start -->/,/<!-- optional-skills:end -->/p' "$ROOT/docs/MACHINE_TYPES.md")"
for line in "${OPTIONAL_SKILLS[@]}"; do
  IFS='|' read -r id fam emp names _ <<<"$line"
  row="| \`${names// /\`, \`}\` | $(says "$emp") | $(says "$fam") |"
  grep -qF -- "$row" <<<"$table" || { echo "FAIL: docs/MACHINE_TYPES.md, optional skill $id, should have: $row" >&2; exit 1; }
done
[[ "$(grep -c '^| .*`' <<<"$table")" == "${#OPTIONAL_SKILLS[@]}" ]] || { echo "FAIL: docs/MACHINE_TYPES.md lists an optional group the script lacks" >&2; exit 1; }
echo "machine types doc: ok"
