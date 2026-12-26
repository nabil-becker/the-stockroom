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
  `task version:status ARTIFACT=<type>/<id>` and `task version:prepare ARTIFACT=<type>/<id>`;
  `task version:check` compares with native versions. Prepare bumps the version and writes the
  CHANGELOG, and never tags or publishes. Do not bump the version by hand first: `version:change`
  refuses when the new version is already declared. After prepare, run `task devcontainer-features:docs`
  for a Feature, since its README is generated. Histories: `versions/<type>/<id>/.semversioner/`.
- This skill is `skills/pr-lifecycle`; its version is `metadata.version` in `SKILL.md`.

## Worktrees

- In a Coder workspace only `/workspaces` survives a restart: use `/workspaces/.worktrees`, not
  `~/.worktrees`.

## Auth

- If `gh`/`git` auth fails, check the links `/var/lib/devcontainer-features/{gh,git}`;
  `dcf-persist /var/lib/devcontainer-features/gh /var/lib/devcontainer-features/git` re-creates them.

## After merge

- Features: the workflow `Devcontainer Features - publish` (`devcontainer-features-release.yaml`) is a
  manual `workflow_dispatch` on `main` and ships only versions already prepared. The change PR runs
  `version:change`; a separate `chore(<id>): prepare x.y.z` PR (`version:prepare` plus docs) must
  merge before the release. Then bump consumer pins.
- This skill: release is not automated yet; consumers take it by git commit through a
  component-registry `format: skills` source.
