#!/bin/bash
# `skillup` and `skillup --all` (update-skills.sh, scripts/update-repos.sh):
# family machines fetch dotfile-matrix with their own read-only deploy key and
# are never asked for a token; employer machines use a short-lived token that
# only the private fetches can see. Commits are shown, and fast-forwarded only
# after a yes.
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

# GitHub over ssh: a key reads only the repos in $T/grants ("key repo"), and only
# after $T/refusals more tries. Real git then talks to the local repo.
export T
cat >"$T/bin/ssh" <<'SHIM'
#!/bin/bash
key="" args="$*"
while [[ $# -gt 1 ]]; do [[ "$1" != -i ]] || key="${2##*/}"; shift; done
repo="${1#*\'tsyche/}"; repo="${repo%.git\'}"
echo "$key $repo token=${SKILLUP_TOKEN:-none} $args" >>"$T/ssh.log"
left="$(cat "$T/refusals" 2>/dev/null || echo 0)"
((left == 0)) || { echo $((left - 1)) >"$T/refusals"; exit 255; }
grep -qxF "$key $repo" "$T/grants" || exit 255
exec "$REAL_GIT" upload-pack "$T/$repo.git"
SHIM
chmod +x "$T/bin/ssh"
echo "id_dotfile_matrix dotfile-matrix" >"$T/grants"
DKEY=.ssh/id_dotfile_matrix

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
  : >"$T/ssh.log"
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
home keys employer
home famkeys family
home later family
home stop family
home famskill family
home empskill employer
home nofwstop
# An alias from before, with the help line that promised a token question.
{
  # shellcheck disable=SC2016  # literal backticks
  echo '# help: skillup: update the agent framework (shared Claude/Codex skills and settings) on this machine | `skillup --all`: the setup repos too (asks for a GitHub token) | `skillup --skills`: choose optional skills again'
  echo "alias skillup='true'"
  echo '# after'
} >>"$T/home-stop/.zshrc.local"
for r in $ALL; do publish "$r" v2; done

## Family: its two repos, with its own key and no token ##

H="$T/home-fam"
origin="$(git -C "$H/Repos/dotfile-matrix" remote get-url origin)"
echo 1 >"$T/refusals" # the key is added while the script waits
run $'\ny' || fail "family update failed"
at dotfile-matrix v2; at untapped v2
at configgy-smalls v1; at scriptorium v1
[[ "$out" == *"v2"* && "$out" == *"file |"* ]] || fail "commits or changed files not shown"
[[ "$out" == *"github.com/tsyche/dotfile-matrix/settings/keys/new"* && "$out" == *"$(cat "$H/$DKEY.pub")"* ]] || fail "key not shown for adding"
[[ "$out" == *"leave OFF"* && "$out" == *"setup-all.sh"* ]] || fail "missing notes"
[[ "$out" != *[Tt]oken* ]] || fail "a family machine heard about a token"
[[ "$(cut -d' ' -f1,2 "$T/ssh.log" | sort -u)" == "id_dotfile_matrix dotfile-matrix" ]] || fail "key used elsewhere: $(cat "$T/ssh.log")"
! grep -v 'StrictHostKeyChecking=yes' "$T/ssh.log" || fail "host key not pinned"
[[ "$(git -C "$H/Repos/dotfile-matrix" remote get-url origin)" == "$origin" ]] || fail "changed the clone's remote"
[[ "$(git -C "$H/Repos/dotfile-matrix" rev-list --count HEAD)" == 2 ]] || fail "fetched the history before the shallow clone"
[[ "$(stamp)" =~ ^[0-9]{10}\ "$(git -C "$T/work-dotfile-matrix" rev-parse HEAD)"$ ]] || fail "wrong setup stamp: '$(stamp)'"
[[ "$out" != *"NOT installed"* ]] || fail "installed update reported as not installed"
rm "$H/.local/state/skillup/setup"

# The key's name is one that the shipped Claude settings keep agents from reading.
jq -e '(.permissions.deny | index("Read(~/.ssh/id_*)")) and (.sandbox.filesystem.denyRead | index("~/.ssh/id_*"))' \
  "$ROOT/config/family-claude-settings.json" >/dev/null || fail "agents may read the deploy key"
[[ "$(basename "$DKEY")" == id_* ]] || fail "key name not covered by the settings"

before="$(cat "$H/$DKEY")"
run "" || fail "second run failed"
[[ -n "$(stamp)" ]] || fail "no setup stamp when already up to date"
[[ "$out" == *"dotfile-matrix: already up to date"* && "$out" != *"settings/keys/new"* ]] || fail "second run found changes or asked again"
[[ "$(cat "$H/$DKEY")" == "$before" ]] || fail "made a new key"

## Family, key never added: the public repo still updates ##

H="$T/home-stop"
echo 99 >"$T/refusals"
! run $'q\ny' || fail "a skipped repo reported success"
rm "$T/refusals"
at dotfile-matrix v1; at untapped v2
[[ -z "$(stamp)" && "$out" != *[Tt]oken* ]] || fail "stamped, or asked for a token"
grep -q '^# help: skillup: .*employer machines need a GitHub token' "$H/.zshrc.local" || fail "old help line not updated"
[[ "$(grep -c 'skillup:' "$H/.zshrc.local")" == 1 && "$(head -1 "$H/.zshrc.local")" == '# mine' && "$(tail -1 "$H/.zshrc.local")" == '# after' ]] || fail "alias file damaged"

## Plain `skillup`: the repos too on family machines, never on employer ones ##

FW_FAIL="$T/missing.git"
H="$T/home-famskill"
! FRAMEWORK_URL="$FW_FAIL" run y "$ROOT/update-skills.sh" || fail "a failed framework update reported success"
at dotfile-matrix v2; at untapped v2
H="$T/home-empskill"
! FRAMEWORK_URL="$FW_FAIL" run y "$ROOT/update-skills.sh" || fail "a failed framework update reported success"
at dotfile-matrix v1; at untapped v1

## Employer: all four, and the token stays inside the private fetches ##

H="$T/home-emp"
run $'tok123\ny' || fail "employer update failed"
for r in $ALL; do at "$r" v2; done
[[ "$out" == *"sync.sh apply"* && "$out" == *"Revoke the token"* ]] || fail "missing closing notes"
[[ "$out" != *tok123* ]] || fail "token printed"
[[ ! -s "$T/ssh.log" && ! -e "$H/$DKEY" ]] || fail "employer machine got a deploy key"
grep -q '^login dotfile-matrix github.com tok123$' "$GIT_LOG" || fail "token not offered to GitHub: $(cat "$GIT_LOG")"
grep -q '^login dotfile-matrix example.com none$' "$GIT_LOG" || fail "token offered to another host"
grep -q '^login untapped github.com none$' "$GIT_LOG" || fail "token used for a public repo"
[[ "$(grep -c '^token=tok123' "$GIT_LOG")" == 3 ]] || fail "token visible outside the private fetches: $(grep '^token=tok123' "$GIT_LOG")"
grep -q '^token=none .* merge ' "$GIT_LOG" || fail "no token-free merge logged"
! grep -q 'token=.* -c .*tok123' "$GIT_LOG" || fail "token on a command line"
! grep -rqF tok123 "$H" || fail "token written to disk"
[[ -n "$(stamp)" ]] || fail "no setup stamp after an employer update"

## Anything but a yes, or no token ##

H="$T/home-no"
for a in n ""; do
  run "$a" || fail "'$a' failed"
  at dotfile-matrix v1; at untapped v1
  [[ "$(tail -1 <<<"$out")" == *"NOT installed: "*dotfile-matrix* ]] || fail "'$a': skipped update not named last"
done
H="$T/home-keys"
! run $'\ny' || fail "a run without a token reported success"
at dotfile-matrix v1; at untapped v2
[[ "$out" == *"No token"* && "$out" != *"Revoke"* ]] || fail "unclear message without a token"
[[ -z "$(stamp)" ]] || fail "setup stamp without an install"

## Repos updated, trusted copies declined: not done yet ##

H="$T/home-later"
trusted_stub
run $'y\nn' || fail "declined review failed"
at dotfile-matrix v2
[[ -z "$(stamp)" ]] || fail "setup stamp though the trusted copies were declined"

## Leftover keystrokes: an extra Enter after the token or key answers no question ##

H="$T/home-keys"
trusted_stub
out="$(HOME="$H" PATH="$T/bin:$PATH" python3 "$ROOT/tests/pty-run.py" \
  "Token (input" 'tok123\n\n\n' "Update these repos?" 'y\n\n' "Install these reviewed copies?" 'y\n' \
  -- "$ROOT/scripts/update-repos.sh" 2>&1)" || fail "terminal run failed"
at dotfile-matrix v2; at untapped v2
[[ -e "$H/trusted-applied" ]] || fail "a leftover Enter answered the trusted-copies question"
[[ -n "$(stamp)" ]] || fail "no setup stamp after the terminal run"

H="$T/home-famkeys"
echo 1 >"$T/refusals"
out="$(HOME="$H" PATH="$T/bin:$PATH" python3 "$ROOT/tests/pty-run.py" \
  "Press Enter once" '\n\n\n' "Update these repos?" 'y\n' \
  -- "$ROOT/scripts/update-repos.sh" 2>&1)" || fail "terminal run with a key failed"
at dotfile-matrix v2

## Local edits and local commits are left alone ##

H="$T/home-edited"
echo mine >"$H/Repos/dotfile-matrix/file"
! run y || fail "a skipped repo reported success"
at dotfile-matrix mine; at untapped v2
[[ "$out" == *"local edits"* ]] || fail "edits not mentioned"

H="$T/home-own"
git -C "$H/Repos/dotfile-matrix" commit -q --allow-empty -m own
! run y || fail "diverged repo reported success"
at dotfile-matrix v1; at untapped v2
[[ "$out" == *"commits of its own"* ]] || fail "divergence not mentioned"

## Without the framework, through skillup; the trusted review still runs ##

H="$T/home-nofw"
mkdir -p "$H/.local/libexec/agent-trusted"
printf '#!/bin/bash\necho "trusted review ran"\n' >"$H/.local/libexec/agent-trusted/trusted-install.sh"
chmod +x "$H/.local/libexec/agent-trusted/trusted-install.sh"
run $'1\ny' "$ROOT/update-skills.sh" --all || fail "skillup --all failed without the framework"
at dotfile-matrix v2; at scriptorium v1
[[ "$out" == *"trusted review ran"* ]] || fail "no trusted-copies review"
[[ ! -e "$H/.agentrc" ]] || fail "installed the framework"
grep -q '^alias skillup=' "$H/.zshrc.local" || fail "no skillup alias"
# The key marks a family machine from now on: no questions, just the repos.
publish untapped v3
run y "$ROOT/update-skills.sh" || fail "plain skillup failed without the framework"
at untapped v3
[[ ! -e "$H/.agentrc" ]] || fail "plain skillup installed the framework"
H="$T/home-nofwstop"
! run "" "$ROOT/update-skills.sh" || fail "unknown machine: ran without a yes"
[[ "$out" == *"Nothing changed"* && ! -e "$H/$DKEY" ]] || fail "unknown machine changed"
H="$T/home-nofw"
! run "" "$ROOT/update-skills.sh" --all --skills || fail "--all accepted another option"

## With the framework: a failed framework update doesn't stop the repos ##

home fwfail family
publish dotfile-matrix v3
# The user's own GIT_SSH_COMMAND must not replace the deploy key's, nor bring up
# the framework's key prompt, which would swallow the next answer.
export FRAMEWORK_URL="$T/missing.git" GIT_SSH_COMMAND=false
! run y "$ROOT/update-skills.sh" --all || fail "a failed framework update reported success"
unset FRAMEWORK_URL GIT_SSH_COMMAND
[[ "$out" == *"framework update failed"* ]] || fail "framework failure not reported"
at dotfile-matrix v3

## Personal machines ##

home pers
git init -q --bare "$H/.agentrc/.git"
publish dotfile-matrix v4
! MACHINE_TYPE=family run y || fail "ran on a personal machine"
[[ "$out" == *"personal machine"* ]] || fail "unclear refusal"
at dotfile-matrix v3
echo "update repos: ok"
