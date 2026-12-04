---
name: pr-lifecycle
description: "Checklist for the GitHub task/PR lifecycle in nabil-becker/the-stockroom: worktree and branch, small PR with a conventional title, local validation with go-task, versioning, opening the PR, watching CI, the merge and ready-for-review policy, and cleanup and release afterwards. Use when starting, opening, fixing, merging or finishing any change in this repo."
---

# PR lifecycle (the-stockroom)

The owner works from a phone: small PRs, short descriptions.

## 1. Branch in a worktree

- `git fetch origin`, then
  `git worktree add -b <type>/<topic> ~/.worktrees/<repo>-<topic> origin/main`.
- Work only there. `/tmp` and `/var/lib` are wiped on container restart; `~/.worktrees` persists.

## 2. Change

- One concern per PR. Follow the ADRs by number; do not restate them.
- Conventional commit titles: `feat(scope): ...`, `fix(workstation): ...`, `chore(...)`,
  `docs(adr): ...`.
- End each commit message with `Co-authored-by: Copilot <223556219+Copilot@users.noreply.github.com>`.

## 3. Validate locally (smallest command first)

- Feature change: `task devcontainer-features:test FEATURE=<id>`; collection checks:
  `task devcontainer-features:lint`.
- Docs: `task devcontainer-features:docs`, then `:docs:check`. After editing a shared helper or
  component: `:common:sync` / `:components:sync`.
- Environment or pins: `task env:check`; `python3 -m unittest discover -s tools/environment`.
- Artifact change: `task version:change ARTIFACT=<type>/<id>`, then `task version:status` and
  `task version:prepare`; `task version:check` compares with native versions.
- Note pre-existing failures in the PR instead of hiding them.

## 4. Push and open

- If `git`/`gh` auth fails, check the links `/var/lib/devcontainer-features/{gh,git}`
  (`.devcontainer/feature-state.sh` re-creates them).
- `gh pr create` with a short body: what, order of steps if any, what is not done. Open as draft
  unless step 6 already holds.

## 5. Watch CI

- `gh pr checks <n> --watch`. On failure: `gh run view --job <id> --log-failed`, fix on the branch.
- Failure already on `main`: fix it in a separate small PR, merge it, then `gh pr update-branch`.
- Public repo, Actions minutes are free; still avoid pointless reruns.

## 6. Merge policy (owner's rules)

- **Agent may merge its own PR** once all required checks pass: squash merge, delete branch.
  Exception: the owner said not to merge.
- **"Ready for review" (not draft) means the owner may merge as-is.** Mark ready only when CI is
  green and nothing is left for the agent. Otherwise keep it draft and say what is pending.

## 7. After merge

- Pull `main`; `git worktree remove ~/.worktrees/<repo>-<topic>` and `git branch -d <branch>`.
- Features: releases are manual `workflow_dispatch` on `main`
  (`devcontainer-features-release*.yaml`). Release, then bump consumer pins.

## Improving this skill

This skill is the single source of truth for the flow. When you hit friction or a deviation (a
failed step, a workaround, a rule the owner states), propose a small PR that updates this skill,
or note it in the PR description. Do not leave the fix only in your head.
