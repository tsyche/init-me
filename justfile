set shell := ["bash", "-euc"]

default:
    @just --list

# shellcheck every script (same as CI)
lint:
    shellcheck init.sh setup-all.sh update-skills.sh scripts/*.sh tests/*.sh

# run all tests (same as CI)
test:
    bash scripts/run-tests.sh

# copy the newer of AGENTS.md / CLAUDE.md over the other
sync-docs:
    if [ AGENTS.md -nt CLAUDE.md ]; then cp AGENTS.md CLAUDE.md; else cp CLAUDE.md AGENTS.md; fi
