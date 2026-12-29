# What each machine type gets

## TL;DR

Setup asks whether a machine is personal, employer-owned or family. Personal gets everything. Employer and family get the shell setup and packages with some left out, plus an optional agent framework. Setup asks about some of its skills; the rest install without asking.

**Last checked against the scripts:** 2026-12-29

## Repos and accounts

| Item | Personal | Employer | Family |
|---|---|---|---|
| `init-me`, `dotfile-matrix`, `untapped` | Yes | Yes, shallow clone | Yes, shallow clone |
| `agentrc` (full agent setup) | Yes | Never | Never |
| Agent framework | Not used; `agentrc` covers it | Asked, default Yes | Asked, default Yes |
| `configgy-smalls` (app preferences) | Yes | Yes, shallow clone | No |
| `scriptorium` and `~/Scripts` | Yes | Yes, shallow clone | No |
| How repos are cloned | SSH key | Short-lived token, removed after setup | Short-lived token, removed after setup; updates use a read-only deploy key |
| Personal and work SSH keys | Yes | No | No |
| Local network key (`id_local`) | Yes | Yes, not registered anywhere | Yes, not registered anywhere |

### Updating the repos later

The setup token is gone after setup. Family machines then use read-only deploy keys. Employer machines keep no access to the setup repos.

| | Family | Employer |
|---|---|---|
| `skillup` | `init-me`, the framework, `dotfile-matrix`, `untapped` | `init-me`, the framework |
| `skillup --all` | The same | Also `dotfile-matrix`, `untapped`, `configgy-smalls` and `scriptorium` |
| Access to private setup repos | This machine's deploy key for `dotfile-matrix` | A new short-lived token each time, cleared right after the download |

- **Always reviewed:** new commits are shown and installed only after a yes. The run ends with the trusted-copies review.
- **The family key** is `~/.ssh/id_dotfile_matrix`. The first `skillup` creates it and shows it; the repo owner adds it on GitHub once, with write access off. It has no passphrase and doesn't expire. It can only read `dotfile-matrix`. To end a machine's access, delete its key in that repo's settings on GitHub.
- **Agents can't read the key** in sandboxed Claude commands or with Claude's Read tool, because the shipped Claude settings block `~/.ssh/id_*`. Other programs running as that user can.
- **If the key isn't added yet,** enter `q`. The rest still updates, and the next `skillup` asks again.
- **Without the framework,** run `git -C ~/Repos/init-me pull --ff-only && ~/Repos/init-me/update-skills.sh --all` the first time. That run adds the `skillup` alias. On a family machine, plain `skillup` works from then on.
- **Skipped with a warning:** a repo with local edits, or with commits GitHub doesn't have.
- **Files only:** new packages, links and scheduled jobs still need `setup-all.sh`. App settings from `configgy-smalls` are not applied, because that replaces the live ones; the command is printed instead.
- **On Linux** the shell config loads straight from `dotfile-matrix`, so its changes apply right after the yes, before the trusted-copies review.
- **Answering no** (or Enter) leaves the update downloaded but not installed. The run says so in a "NOT installed" line. Keys pressed before a question appears are ignored, so an extra Enter after the token or key can't answer it.

### Update reminder

Employer and family machines with the `skillup` alias show one line when a terminal opens, at most once a day. Nothing updates by itself, because hooks run with the person's permissions and their changes must be reviewed.

| Shown when | Line |
|---|---|
| A framework update is waiting, and 7 days have passed since the last one was installed | "Agent update available. Run `skillup`." |
| Family, with the `dotfile-matrix` key: an update to it is waiting, and 7 days have passed since the last complete update | "Setup update available. Run `skillup`." |
| Both of the above | "Agent and setup updates available. Run `skillup`." |
| No key: 30 days have passed since the last complete `skillup --all` | The setup's age in days, and to ask the repo owner to run `skillup --all` |
| The key exists, but no check with it has worked in the last 30 days: 30 days have passed since the last complete update | The setup's age in days, and to run `skillup` |

- **Only a real install counts.** These don't reset the clock: a declined update, a skipped or failed repo, or declined trusted copies.
- **Setup goes by age without the key,** because the machine can't check private repos. The count starts at the first terminal opened after setup, and `setup-all.sh` does not reset it.
- **The check for updates** runs in the background at most once a day, with the read-only deploy keys. Its result shows in the next new terminal.
- **Where it lives:** `scripts/skillup-reminder.sh` in `dotfile-matrix`. Its state is in `~/.local/state/skillup/`.

## Agent setup

| Item | Personal | Employer or family, framework accepted | Family, framework declined | Employer, framework declined |
|---|---|---|---|---|
| Skills | All | The lists below | None | None |
| Shared rules, scripts and hooks | Yes | Yes | No | No |
| Memories and plans | Yes | Their own only; family starts with an empty idea inbox | No | No |
| Claude Code settings | Personal | Framework base plus the owner's own | Baseline: sandbox on, credential files blocked | None |
| `plans` and `idea` shell commands | Yes | Yes, updated with the setup repos | Yes, updated with the setup repos | Yes, updated with the setup repos |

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
- **`ship-plan` guard:** it runs only from the trusted copies, so the skill refuses to work until the trusted-copies review is accepted.

**In the framework, installed on neither:**

<!-- unshipped-skills:start -->
- `audit-skills`, `consolidate-skills`, `skill-trust`
<!-- unshipped-skills:end -->

## Packages

Every machine starts from the same package lists in `dotfile-matrix`. Personal machines install all of them. The others skip names written to `~/.install-exclude.local`, which can be edited later.

| Package | Employer | Family on macOS | Family on Linux |
|---|---|---|---|
| Claude Code, Codex | Yes | Asked | Asked |
| Cline, Grok Build, OpenCode, Pi | No | Asked | Asked |
| Antigravity CLI | No | Asked | Not in the Linux list |
| Goose CLI, Block Buzz | No | No | No |
| `gh`, `glab` | No | Asked | Asked |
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
