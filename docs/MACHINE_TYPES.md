# What each machine type gets

## TL;DR

Setup asks whether a machine is personal, employer-owned or family. Personal gets everything. Employer and family get the shell setup and packages with some left out, plus an optional agent framework. Setup asks about some of its skills; the rest install without asking.

**Last checked against the scripts:** 2026-12-27

## Repos and accounts

| Item | Personal | Employer | Family |
|---|---|---|---|
| `init-me`, `dotfile-matrix`, `untapped` | Yes | Yes, shallow clone | Yes, shallow clone |
| `agentrc` (full agent setup) | Yes | Never | Never |
| Agent framework | Not used; `agentrc` covers it | Asked, default Yes | Asked, default Yes |
| `configgy-smalls` (app preferences) | Yes | Yes, shallow clone | No |
| `scriptorium` and `~/Scripts` | Yes | Yes, shallow clone | No |
| How repos are cloned | SSH key | Short-lived token, removed after setup | Short-lived token, removed after setup |
| Personal and work SSH keys | Yes | No | No |
| Local network key (`id_local`) | Yes | Yes, not registered anywhere | Yes, not registered anywhere |

### Updating the repos later

The token is gone after setup, so employer and family machines can't pull private repos on their own.

- **`skillup`** updates `init-me` and the framework. It needs no token.
- **`skillup --all`** then updates `dotfile-matrix` and `untapped`, plus `configgy-smalls` and `scriptorium` on employer machines. It asks for a new short-lived token and clears it right after the download, then shows the new commits and updates only after a yes. It ends with the trusted-copies review.
- **Without the framework,** run `git -C ~/Repos/init-me pull --ff-only && ~/Repos/init-me/update-skills.sh --all` the first time. That run adds the `skillup` alias.
- **Skipped with a warning:** a repo with local edits, or with commits GitHub doesn't have.
- **Files only:** new packages, links and scheduled jobs still need `setup-all.sh`. App settings from `configgy-smalls` are not applied, because that replaces the live ones; the command is printed instead.
- **On Linux** the shell config loads straight from `dotfile-matrix`, so its changes apply right after the yes, before the trusted-copies review.

## Agent setup

| Item | Personal | Employer or family, framework accepted | Family, framework declined | Employer, framework declined |
|---|---|---|---|---|
| Skills | All | The lists below | None | None |
| Shared rules, scripts and hooks | Yes | Yes | No | No |
| Memories and plans | Yes | Their own only; family starts with an empty idea inbox | No | No |
| Claude Code settings | Personal | Framework base plus the owner's own | Baseline: sandbox on, credential files blocked | None |
| `plans` and `idea` shell commands | Yes | Yes, updated by `skillup --all` | Yes, updated by `skillup --all` | Yes, updated by `skillup --all` |

### Skills on employer and family machines

A skill arrives only if it is in one of the lists in [`scripts/agentrc-light.sh`](../scripts/agentrc-light.sh) and in the last published `agentrc-framework` export. Tests keep these lists equal to the script, and fail on the framework owner's machine when a framework skill has no decision yet.

**Both, without asking:**

<!-- shared-skills:start -->
- **Audits:** `audit-code`, `audit-docs`, `audit-plans`, `audit-roadmap`, `audit-tests`, `audit-usability`, `audit-ux-e2e`, `audit-workflow`, `drift-check`
- **Building and changing code:** `investigate-first`, `lean-build`, `make-to-just`, `migration`, `safe-refactor`, `surgical-patch`, `verify-and-stop`
- **Git and reviews:** `commit-message`, `pr-comments-resolve`, `pr-summary`
- **Planning and docs:** `consolidate-docs`, `goal-prompt`, `handoff-prompt`, `init-repo`, `next-up`, `plan-up`
- **Machine and tools:** `find-skills`, `system-cleanup`
<!-- shared-skills:end -->

**Family only, without asking:**

<!-- family-only-skills:start -->
- `idea`
<!-- family-only-skills:end -->

**Asked about, one question per row:**

<!-- optional-skills:start -->
| Skills | Employer | Family |
|---|---|---|
| `deeper` | Asked, default Yes | Asked, default Yes |
| `caveman`, `caveman-commit`, `caveman-compress`, `caveman-explore`, `caveman-help`, `caveman-review`, `cavecrew` | Asked, default Yes | Asked, default Yes |
| `ship-plan` | Asked, default No | Asked, default No |
| `qa-verify`, `qa-verify-implement` | Asked, default Yes | Asked, default No |
| `generate-gtg` | Never | Asked, default Yes |
| `idea-vet`, `monetize-up`, `clone-website` | Never | Asked, default No |
<!-- optional-skills:end -->

- **When it asks:** a setup run asks every question again, with the last answer as the default. `skillup` asks only about new groups; `skillup --skills` asks about all of them.
- **Answering no** removes the skill. One edited on that machine goes only after a second yes, and a backup is kept. Ideas, logs and plans always stay.
- **Not in the export yet:** `deeper`, `idea-vet` and `ship-plan`. Their questions appear after the next export; the `ship-plan` guard then runs only from the trusted copies, so the skill refuses to work until the trusted-copies review is accepted.

**In the framework, installed on neither:**

<!-- unshipped-skills:start -->
- `audit-skills`, `consolidate-skills`, `skill-trust`
<!-- unshipped-skills:end -->

## Packages

Every machine starts from the same package lists in `dotfile-matrix`. Personal machines install all of them. The others skip names written to `~/.install-exclude.local`, which can be edited later.

| Package | Employer | Family on macOS | Family on Linux |
|---|---|---|---|
| Claude Code | Yes | Asked | Yes |
| Codex | Yes | Asked | No |
| Cline | No | Asked | No |
| Grok Build, OpenCode, Pi | No | Asked | Yes |
| Antigravity CLI | No | Asked | Not in the Linux list |
| Goose CLI, Block Buzz | No | No | No |
| Devin Desktop | No | Asked | Not in the Linux list |
| Beekeeper Studio, Bruno, Charles, UTM | Yes, macOS only | Asked | Not in the Linux list |
| Cryptomator, Delta Chat, RustDesk, Syncthing, Tailscale | No | Yes | Yes |
| Bitwarden, ngrok, OBS, OpenVPN Connect | No | Yes | Not in the Linux list |
| KeePassXC | Asked | Yes | Yes |
| Starship | Asked | Asked | Asked |
| Microsoft Edge | Asked, macOS only | Asked | Not in the Linux list |
| Steam | No | Asked | Not in the Linux list |

In this table, "Asked" always defaults to No. Declining the framework does not skip the coding tools, and accepting it does not install them.

`untapped` installs extra tools from GitHub releases. Personal and employer machines use the list in `scriptorium`; family machines start with an empty list.

## Background jobs

| Item | Personal | Employer | Family |
|---|---|---|---|
| Nightly package updates (macOS) | Yes | Yes | Yes |
| Maintenance job and phone alerts (macOS) | Yes, own topic | No | Yes, separate topic |
| hookline (phone approvals) | Reminder to install it | No | No |

## Known gaps

These are what the scripts do today, not decisions:

- **Family on Linux:** AI tools are meant to be opt-in, but only Codex and Cline are excluded. Claude Code, Grok Build, OpenCode and Pi install without a question.
- **`gh` and `glab` on macOS:** `init.sh` skips or asks about them, but the Brewfile installs both on every machine type.
