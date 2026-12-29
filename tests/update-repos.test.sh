#!/bin/bash
# `skillup --all` (update-skills.sh --all, scripts/update-repos.sh): fetches the
# setup repos with a short-lived token that only the private fetches can see,
# shows the commits, and fast-forwards only after a yes.
set -euo pipefail
# Under /bin/bash, as the scripts run: on macOS that is bash 3.2.
[[ -n "${UPDATE_REPOS_REEXEC:-}" || ! -x /bin/bash ]] || UPDATE_REPOS_REEXEC=1 exec /bin/bash "$0" "$@"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
out=""
fail() { echo "FAIL: $*"$'\n'"$out" >&2; exit 1; }

printf '[user]\n\tname = t\n\temail = t@example.com\n[init]\n\tdefaultBranch = main\n' >"$T/gitconfig"
export GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_CONFIG_NOSYSTEM=1
unset MACHINE_TYPE SKILLUP_TOKEN GITHUB_TOKEN GH_TOKEN GIT_SSH_COMMAND
ALL="dotfile-matrix configgy-smalls scriptorium untapped"

# A git that logs each call and whether the token was in its environment. For a
# fetch it also asks the call's own credential setup for a login, for GitHub and
# for another host. The real fetch then runs against a local repo.
REAL_GIT="$(command -v git)"
export REAL_GIT GIT_LOG="$T/git.log"
mkdir "$T/bin"
cat >"$T/bin/git" <<'SHIM'
#!/bin/bash
echo "token=${SKILLUP_TOKEN:-none} $*" >>"$GIT_LOG"
if [[ " $* " == *" fetch "* ]]; then
  opts=() name=""
  while [[ "$1" != fetch ]]; do
    [[ "$1" != -C ]] || name="${2##*/}"
    opts+=("$1" "$2"); shift 2
  done
  for host in github.com example.com; do
    pw="$(printf 'protocol=https\nhost=%s\n\n' "$host" | "$REAL_GIT" "${opts[@]}" credential fill 2>/dev/null | sed -n 's/^password=//p')"
    echo "login $name $host ${pw:-none}" >>"$GIT_LOG"
  done
  exec "$REAL_GIT" "${opts[@]}" "$@"
fi
exec "$REAL_GIT" "$@"
SHIM
chmod +x "$T/bin/git"

for r in $ALL; do
  git init -q --bare "$T/$r.git"
  git init -q "$T/work-$r"
  git -C "$T/work-$r" remote add origin "$T/$r.git"
done
publish() { # REPO TEXT
  echo "$2" >"$T/work-$1/file"
  git -C "$T/work-$1" add -A
  git -C "$T/work-$1" commit -qm "$2"
  git -C "$T/work-$1" push -q origin HEAD
}
for r in $ALL; do publish "$r" old; publish "$r" v1; done

H=""
home() { # NAME TYPE — shallow clones like setup's; every repo, so a wrong one would show
  local r
  H="$T/home-$1"
  mkdir -p "$H/Repos"
  echo '# mine' >"$H/.zshrc.local"
  for r in $ALL; do git clone -q --depth=1 "file://$T/$r.git" "$H/Repos/$r"; done
  [[ -z "${2:-}" ]] || overlay "$2"
}
overlay() { # TYPE
  git init -q --bare "$H/.agentrc/.git"
  git --git-dir="$H/.agentrc/.git" config agentrc.role overlay
  git --git-dir="$H/.agentrc/.git" config agentrc.machineType "$1"
}
run() { # ANSWERS [script args...]
  local answers="$1"
  shift
  : >"$GIT_LOG"
  [[ $# -gt 0 ]] || set -- "$ROOT/scripts/update-repos.sh"
  out="$(HOME="$H" PATH="$T/bin:$PATH" "$@" 2>&1 <<<"$answers")"
}
stamp() { cat "$H/.local/state/skillup/setup" 2>/dev/null || true; }
trusted_stub() { # stale until applied
  local ti="$H/.local/libexec/agent-trusted/trusted-install.sh"
  mkdir -p "${ti%/*}"
  cat >"$ti" <<'STUB'
#!/bin/bash
[[ ! -e "$HOME/trusted-applied" ]] || { echo "all up to date"; exit 0; }
[[ "${1:-}" != --apply ]] || { touch "$HOME/trusted-applied"; exit 0; }
echo "  $0 --apply 0123456789ab"
exit 1
STUB
  chmod +x "$ti"
}
at() { [[ "$(cat "$H/Repos/$1/file")" == "$2" ]] || fail "$1: expected $2, got $(cat "$H/Repos/$1/file")"; }

home fam family
home emp employer
home no family
home edited family
home own family
home nofw
home keys family
home later family
for r in $ALL; do publish "$r" v2; done

## Family: its two repos, and the token stays inside the private fetch ##

H="$T/home-fam"
run $'tok123\ny' || fail "family update failed"
at dotfile-matrix v2; at untapped v2
at configgy-smalls v1; at scriptorium v1
[[ "$out" == *"v2"* && "$out" == *"file |"* ]] || fail "commits or changed files not shown"
[[ "$out" == *"Revoke the token"* && "$out" == *"setup-all.sh"* ]] || fail "missing closing notes"
[[ "$out" != *tok123* ]] || fail "token printed"
grep -q '^login dotfile-matrix github.com tok123$' "$GIT_LOG" || fail "token not offered to GitHub: $(cat "$GIT_LOG")"
grep -q '^login dotfile-matrix example.com none$' "$GIT_LOG" || fail "token offered to another host"
grep -q '^login untapped github.com none$' "$GIT_LOG" || fail "token used for a public repo"
[[ "$(grep -c '^token=tok123' "$GIT_LOG")" == 1 ]] || fail "token visible outside the private fetch: $(grep '^token=tok123' "$GIT_LOG")"
grep -q '^token=none .* merge ' "$GIT_LOG" || fail "no token-free merge logged"
! grep -q 'token=.* -c .*tok123' "$GIT_LOG" || fail "token on a command line"
! grep -rqF tok123 "$H" || fail "token written to disk"
[[ "$(git -C "$H/Repos/dotfile-matrix" rev-list --count HEAD)" == 2 ]] || fail "fetched the history before the shallow clone"

[[ "$(stamp)" =~ ^[0-9]{10}$ ]] || fail "no setup stamp after an update: '$(stamp)'"
[[ "$out" != *"NOT installed"* ]] || fail "installed update reported as not installed"
rm "$H/.local/state/skillup/setup"

run $'tok123\ny' || fail "second run failed"
[[ -n "$(stamp)" ]] || fail "no setup stamp when already up to date"
[[ "$out" == *"dotfile-matrix: already up to date"* ]] || fail "second run found changes"

## Employer: all four ##

H="$T/home-emp"
run $'tok123\ny' || fail "employer update failed"
for r in $ALL; do at "$r" v2; done
[[ "$out" == *"sync.sh apply"* ]] || fail "no note about app settings"

## Anything but a yes, or no token ##

H="$T/home-no"
for a in n ""; do
  run $'tok123\n'"$a" || fail "'$a' failed"
  at dotfile-matrix v1; at untapped v1
  [[ "$(tail -1 <<<"$out")" == *"NOT installed: "*dotfile-matrix* ]] || fail "'$a': skipped update not named last"
done
! run $'\ny' || fail "a run without a token reported success"
at dotfile-matrix v1; at untapped v2
[[ "$out" == *"No token"* && "$out" != *"Revoke"* ]] || fail "unclear message without a token"
[[ -z "$(stamp)" ]] || fail "setup stamp without an install"

## Repos updated, trusted copies declined: not done yet ##

H="$T/home-later"
trusted_stub
run $'tok123\ny\nn' || fail "declined review failed"
at dotfile-matrix v2
[[ -z "$(stamp)" ]] || fail "setup stamp though the trusted copies were declined"

## Leftover keystrokes: an extra Enter after the token answers no question ##

H="$T/home-keys"
trusted_stub
out="$(HOME="$H" PATH="$T/bin:$PATH" python3 "$ROOT/tests/pty-run.py" \
  "Token (input" 'tok123\n\n\n' "Update these repos?" 'y\n\n' "Install these reviewed copies?" 'y\n' \
  -- "$ROOT/scripts/update-repos.sh" 2>&1)" || fail "terminal run failed"
at dotfile-matrix v2; at untapped v2
[[ -e "$H/trusted-applied" ]] || fail "a leftover Enter answered the trusted-copies question"
[[ -n "$(stamp)" ]] || fail "no setup stamp after the terminal run"

## Local edits and local commits are left alone ##

H="$T/home-edited"
echo mine >"$H/Repos/dotfile-matrix/file"
! run $'tok123\ny' || fail "a skipped repo reported success"
at dotfile-matrix mine; at untapped v2
[[ "$out" == *"local edits"* ]] || fail "edits not mentioned"

H="$T/home-own"
git -C "$H/Repos/dotfile-matrix" commit -q --allow-empty -m own
! run $'tok123\ny' || fail "diverged repo reported success"
at dotfile-matrix v1; at untapped v2
[[ "$out" == *"commits of its own"* ]] || fail "divergence not mentioned"

## Without the framework, through skillup; the trusted review still runs ##

H="$T/home-nofw"
mkdir -p "$H/.local/libexec/agent-trusted"
printf '#!/bin/bash\necho "trusted review ran"\n' >"$H/.local/libexec/agent-trusted/trusted-install.sh"
chmod +x "$H/.local/libexec/agent-trusted/trusted-install.sh"
run $'1\ntok123\ny' "$ROOT/update-skills.sh" --all || fail "skillup --all failed without the framework"
at dotfile-matrix v2; at scriptorium v1
[[ "$out" == *"trusted review ran"* ]] || fail "no trusted-copies review"
[[ ! -e "$H/.agentrc" ]] || fail "installed the framework"
grep -q '^alias skillup=' "$H/.zshrc.local" || fail "no skillup alias"
! run "" "$ROOT/update-skills.sh" --all --skills || fail "--all accepted another option"

## With the framework: a failed framework update doesn't stop the repos ##

home fwfail family
publish dotfile-matrix v3
# The user's own GIT_SSH_COMMAND must not bring up the deploy key prompt, which
# would swallow the token.
export FRAMEWORK_URL="$T/missing.git" GIT_SSH_COMMAND=false
! run $'tok123\ny' "$ROOT/update-skills.sh" --all || fail "a failed framework update reported success"
unset FRAMEWORK_URL GIT_SSH_COMMAND
[[ "$out" == *"framework update failed"* ]] || fail "framework failure not reported"
at dotfile-matrix v3

## Personal machines ##

home pers
git init -q --bare "$H/.agentrc/.git"
publish dotfile-matrix v4
! MACHINE_TYPE=family run $'tok123\ny' || fail "ran on a personal machine"
[[ "$out" == *"personal machine"* ]] || fail "unclear refusal"
at dotfile-matrix v3
echo "update repos: ok"
