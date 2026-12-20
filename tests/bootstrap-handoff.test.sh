#!/bin/bash
# setup-all.sh must tell bootstrap.sh not to open a shell: an exec'd zsh there
# held the PAT in its environment before purge_github_credentials ever ran.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
fail() { echo "FAIL: $*" >&2; exit 1; }

export_line="$(grep -n '^export BOOTSTRAP_NO_SHELL=1$' "$ROOT/setup-all.sh" | cut -d: -f1)"
run_line="$(grep -n 'run_step "dotfile-matrix bootstrap"' "$ROOT/setup-all.sh" | cut -d: -f1)"
purge_line="$(grep -n '^purge_github_credentials$' "$ROOT/setup-all.sh" | cut -d: -f1)"
[[ -n "$export_line" ]] || fail "BOOTSTRAP_NO_SHELL not exported"
[[ -n "$run_line" && -n "$purge_line" ]] || fail "bootstrap step or purge not found"
(( export_line < run_line && run_line < purge_line )) || fail "wrong order: export, bootstrap, purge"
echo "bootstrap-handoff: ok"
