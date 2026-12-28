# init-me

## TL;DR

Bash bootstrap for a blank macOS/Linux machine (`init.sh`, `setup-all.sh`, `update-skills.sh`, `scripts/install-agentrc.sh`). It is public only so the `curl` one-liner works without a GitHub login; nobody else uses it and the repos it clones are private, so keep repo hygiene light.

## Commands

- `just lint` — shellcheck all scripts (same as CI)
- `just test` — run `tests/*.test.sh` (same as CI)
- `just sync-docs` — keep AGENTS.md and CLAUDE.md identical

## Invariants (do not break)

- The GitHub PAT is never written to disk; credential cache is purged and the macOS `osxkeychain` entry removed after the last clone (see README "Creating the PAT").
- Employer-owned and family machines clone with `--depth=1`; employer machines skip agentrc.
- No secrets, tokens or machine-specific paths in tracked files: the repo is public.
- `main` is mirrored to GitLab by `.github/workflows/mirror-gitlab.yml` on every push; GitHub is the source of truth.

## Docs

What each machine type gets lives in [docs/MACHINE_TYPES.md](docs/MACHINE_TYPES.md); update it in the same change as any machine-type rule here or in dotfile-matrix's `bootstrap.sh`. Other user-facing behavior lives in [README.md](README.md); keep it in step with the scripts (it drifts: `/audit-docs` last ran 2026-11-19). Doc stats history: `docs/ledger/DOC_STATS_HISTORY.md`.
