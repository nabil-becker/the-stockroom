# the-stockroom specifics

Applies only in `nabil-becker/the-stockroom`; other repos ignore this file.

## Validate

- Feature: `task devcontainer-features:test FEATURE=<id>`; collection: `task devcontainer-features:lint`.
- Docs: `task devcontainer-features:docs`, then `:docs:check`. After editing a shared helper or
  component: `task devcontainer-features:common:sync` / `:components:sync`.
- Environment or pins: `task env:check`; `python3 -m unittest discover -s tools/environment`.
- Versioning: `python3 -m unittest discover -s tools/versioning` (via `uv run --locked`).
- Never prune the host Docker daemon from a test task.

## Version artifact changes

- `task version:change ARTIFACT=<type>/<id> TYPE=<major|minor|patch> DESCRIPTION="..."`, then
  `task version:status` and `task version:prepare`; `task version:check` compares with native
  versions. Prepare never tags or publishes. Histories: `versions/<type>/<id>/.semversioner/`.
- This skill is `skills/pr-lifecycle`; its version is `metadata.version` in `SKILL.md`.

## Auth

- If `gh`/`git` auth fails, check the links `/var/lib/devcontainer-features/{gh,git}`;
  `dcf-persist /var/lib/devcontainer-features/gh /var/lib/devcontainer-features/git` re-creates them.

## After merge

- Features: releases are manual `workflow_dispatch` on `main`
  (`devcontainer-features-release*.yaml`). Release, then bump consumer pins.
- This skill: release is not automated yet; consumers take it by git commit through a
  component-registry `format: skills` source.
