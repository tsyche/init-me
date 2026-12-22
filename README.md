# init-me

[![ci](https://github.com/tsyche/init-me/actions/workflows/ci.yml/badge.svg)](https://github.com/tsyche/init-me/actions/workflows/ci.yml)

## TL;DR

Bootstrap a blank macOS or Linux machine into the tracked personal setup.
Personal installs safely adopt agentrc's `$HOME` worktree; reduced-trust
machine types receive narrower configuration.

## Usage

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/tsyche/init-me/main/init.sh || curl -fsSL https://gitlab.com/tsyche/init-me/-/raw/main/init.sh)
```

Tries GitHub first, falls back to the GitLab mirror if that fetch fails —
same script either way. A GitHub Actions workflow mirrors `main` and tags to
GitLab on every push.

You'll be prompted for:
1. What kind of machine this is — personal, employer-owned, or a
   family/other person's machine you're setting up for someone else, not
   your own daily use (changes the credential mechanism and what gets
   installed below, see [`init.sh`](init.sh) for details)
2. Homebrew install (sudo password, macOS only first time)
3. Personal machines: `gh auth login` (opens browser — log in and approve).
   On macOS, then create a `github-personal` key in Secretive and save its
   public key to `~/.ssh/secretive/github-personal.pub`; init.sh links it as
   `~/.ssh/id_personal.pub` and registers it (Linux generates a dated
   ed25519 key instead). It also pins the Secretive cask, so upgrades are by hand.
   Employer-owned and family/other-person machines: a GitHub Personal Access
   Token instead (no gh CLI, no SSH keys tied to your own GitHub identities)
   for the initial clone — family machines then get an optional follow-up
   prompt to set up `gh`/`glab` for real, logged into the machine's own
   owner's accounts, not yours

Everything else is automated.

### Creating the PAT (employer-owned / family machines)

Generate a **fine-grained** token immediately before running, at GitHub →
Settings → Developer settings → Personal access tokens → Fine-grained tokens:

| Field | Value |
|---|---|
| Resource owner | `tsyche` (the account owning these repos) |
| Repository access | Select `dotfile-matrix`, `configgy-smalls`, and `scriptorium` (the agent framework uses its own deploy key, not this token) |
| Permissions | Repository → **Contents: Read-only** (nothing else) |
| Expiration | Shortest offered — a bootstrap takes minutes, not days |

Enter it at git's password prompt (the username is pre-filled). **Revoke it
once setup finishes** rather than waiting for expiry.

Employer machines skip agent configuration. Family machines clone the private
agent repository only when the optional allowlisted skills/scripts copy is
selected, so their token needs that additional repository in that case.

The token is never written to disk by these scripts, and cleanup after the
last clone purges git's credential cache, resets `credential.helper`, and
deletes any macOS Keychain entry. That last step matters: macOS ships
`credential.helper=osxkeychain` in its **system** gitconfig, which would
otherwise persist your token in the login Keychain permanently — and being
system-level, it survives anything set or unset at `--global` scope.

## What it sets up

| Repo | Destination | What it is |
|------|-------------|------------|
| `dotfile-matrix` | `~/Repos/dotfile-matrix` | Shell config, Brewfile, symlinks, SSH keys |
| `agentrc` | `~/.agentrc/.git` + `$HOME` worktree | Portable Claude/Codex configuration and shared agent tooling |
| `configgy-smalls` | `~/Repos/configgy-smalls` | GUI app preferences (iTerm2, etc.) |
| `scriptorium` | `~/Repos/scriptorium` | Personal scripts |

After cloning, hands off to [`setup-all.sh`](setup-all.sh) (syncs the repos, sets up `~/Scripts`
and `~/.agents/skills` symlinks, purges the GitHub credential once nothing needs
it anymore), which in turn runs `dotfile-matrix/bootstrap.sh` for everything else
(packages, SSH key generation, runtimes, etc.). `setup-all.sh` is also its own
standalone entry point — safe to re-run directly (`~/Repos/init-me/setup-all.sh`)
any time you just want to re-sync/re-run setup without repeating the credential
flow from scratch. On personal machines it also offers to fill in
`~/.config/agentrc/framework.env` when `~/Repos` already holds something to detect.

Employer-owned and family/other-person machines don't get the full set above — both are meant to hold less of *your* personal material, just less of it:

| Machine type | `agentrc` | `configgy-smalls` | `scriptorium` |
|---|---|---|---|
| Personal | Full `$HOME` worktree | Full clone | Full clone |
| Employer-owned | Never cloned. Optional agent framework instead (see below) | Shallow clone (depth 1) | Shallow clone (depth 1) |
| Family/other-person | Never cloned. Optional agent framework instead (see below). Without it, gets a baseline `~/.claude/settings.json` (`config/family-claude-settings.json`: sandbox on, credential files unreadable, prompts for push/`sudo`/`rm -rf`, bypass mode off), installed only if none exists | Skipped | Skipped |

Family/other-person machines also install family-relevant tools (Syncthing, a personal VPN client, Cryptomator, etc.) by default rather than excluding them — the opposite default from employer-owned machines. Instead of being installed by default, Steam and Microsoft Edge (macOS) and Starship (every OS) each get a prompt that defaults to No. Two more prompts on macOS ask whether to also install other dev tools (devin-desktop, Beekeeper Studio, Bruno, Charles, UTM) and AI coding tools (Claude Code, Codex, Grok Build, OpenCode, Cline, Pi, Antigravity CLI); declining either just adds them to `~/.install-exclude.local`, editable anytime.

### Agent framework (family and employer machines)

`setup-all.sh` asks once, before bootstrap, whether to install the agent
framework, and installs it at Step 4 with `scripts/framework-install.sh`:

- **Framework:** the `agentrc-framework` repo (exported from `agentrc`; no
  memory, plans or personal settings), cloned to
  `~/.local/share/agentrc-framework` with a per-machine read-only deploy key.
  On first run it prints the key for the repo owner to add on GitHub.
- **Overlay:** `~/.agentrc/.git` with `$HOME` as worktree, holding this
  person's own config. Local only, or pushed to a remote they choose; an
  employer overlay may never point at the framework owner's GitHub.
- **Personal rules:** `~/.claude/CLAUDE.personal.md` is started from the
  framework's `CLAUDE.personal.example.md` if missing; an existing one is
  never overwritten.
- **Updates:** run `skillup` (alias added to `~/.zshrc.local`, listed in
  `helpme`). Incoming commits are shown before they are applied, and a file
  edited or deleted on the machine is replaced only after a yes, with a backup
  in `~/.agentrc/backup/<timestamp>/`. An old skills-only install
  (`~/.claude/.agentrc-light-installed`) is migrated on the first run.
- **Trusted copies:** hooks run reviewed, read-only copies of their scripts.
  `setup-all.sh` ends by showing the diff and asking to install them; if you
  decline, its last line is the review command to run later.

## Migrating a legacy personal machine

Do not pull `agentrc` while its Git metadata still lives at
`~/.claude/.git`: the migrated repository uses `$HOME` as its worktree, so a
pull through the old `~/.claude` worktree can place files under the wrong
paths. Close all agent sessions, update the normal `init-me` checkout, and
preserve the old metadata before installing. Two cases:

If `~/.claude/.agentrc/AGENTS.md` already exists, a migrated tree was pulled
through the wrong worktree root. The installer detects that state and stops.
Preserve and quarantine the five misplaced tracked paths
before installing; this leaves real live configuration and runtime state under
`~/.claude` untouched:

```bash
git -C "$HOME/Repos/init-me" pull --ff-only

wrong_root_backup="$HOME/agentrc-wrong-root-backup-$(date +%Y%m%d%H%M%S)"
mkdir -p "$wrong_root_backup"
git -C "$HOME/.claude" status --short --branch | tee "$wrong_root_backup/status.txt"
git -C "$HOME/.claude" bundle create "$wrong_root_backup/clauderc.bundle" --all
git -C "$HOME/.claude" bundle verify "$wrong_root_backup/clauderc.bundle"
mv "$HOME/.claude/.git" "$wrong_root_backup/clauderc.git"

for wrong_root_path in .agentrc .claude .codex .gitignore README.md; do
  if [[ -e "$HOME/.claude/$wrong_root_path" \
    || -L "$HOME/.claude/$wrong_root_path" ]]; then
    mv "$HOME/.claude/$wrong_root_path" "$wrong_root_backup/$wrong_root_path"
  fi
done

"$HOME/Repos/init-me/scripts/install-agentrc.sh" \
  git@github.com:tsyche/agentrc.git
```

For a normal legacy checkout with none of those nested directories, use this
sequence instead:

```bash
git -C "$HOME/Repos/init-me" pull --ff-only

legacy_backup="$HOME/agentrc-legacy-backup-$(date +%Y%m%d%H%M%S)"
mkdir -p "$legacy_backup"
git -C "$HOME/.claude" status --short --branch | tee "$legacy_backup/status.txt"
git -C "$HOME/.claude" log --oneline '@{u}..HEAD' > "$legacy_backup/local-commits.txt"
git -C "$HOME/.claude" diff --binary > "$legacy_backup/working-tree.patch"
git -C "$HOME/.claude" diff --cached --binary > "$legacy_backup/index.patch"
git -C "$HOME/.claude" bundle create "$legacy_backup/clauderc.bundle" --all
git -C "$HOME/.claude" bundle verify "$legacy_backup/clauderc.bundle"
mv "$HOME/.claude/.git" "$legacy_backup/clauderc.git"

"$HOME/Repos/init-me/scripts/install-agentrc.sh" \
  git@github.com:tsyche/agentrc.git
```

The installer preserves conflicting tracked files under a timestamped
`~/agentrc-bootstrap-backup/` directory. Review that directory, the recorded
local commits, and the new repository status before launching an agent or
allowing session sync:

```bash
git -C "$HOME" --git-dir="$HOME/.agentrc/.git" --work-tree="$HOME" \
  status --short --branch
```

New local-only files may remain visible in the new worktree; modified tracked
files are restored from the remote while their prior versions remain in the
bootstrap backup for deliberate conflict resolution.

## When a run fails

Every run writes three things. Check them in this order:

| File | Answers |
|---|---|
| `~/bootstrap-steps.log` | **How far did it get?** One line per section entered, plus `COMPLETE` only on a clean finish. Its absence means it died before the first section. |
| `~/bootstrap-error.log` | **Why did it stop?** The line number and command from `bootstrap.sh`'s error trap. |
| `~/bootstrap-logs/*.log` | Full transcript of the run, timestamped. |

The first two are written by direct file append specifically so they survive
a crash — the transcript goes through `tee`, which can lose buffered output
at exactly the moment a script dies.

Failures are reported with the real exit code and what it means, not a
generic "had issues": a missing or non-executable script gets its own
explicit message before it's even invoked; `rc=126` means it couldn't be
executed; `rc=127` means it ran but called a command that doesn't exist;
anything else reports the raw exit code.

To run `bootstrap.sh` alone and watch it live, bypassing the log capture:

```bash
cd ~/Repos/dotfile-matrix
BOOTSTRAP_LOG_ACTIVE=1 MACHINE_TYPE=employer bash -x bootstrap.sh
```

`BOOTSTRAP_LOG_ACTIVE=1` skips the internal `tee`, so everything goes
straight to the terminal; `bash -x` prints each command as it executes.

## Platform support

| Platform | Status |
|----------|--------|
| macOS | ✅ Supported |
| Linux | ✅ Supported |
| Windows | 🔜 Future — run inside WSL or Git Bash in the meantime |
