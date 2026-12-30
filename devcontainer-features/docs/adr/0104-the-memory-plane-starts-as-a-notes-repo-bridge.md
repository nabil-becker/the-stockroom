# The memory plane starts as a notes repo bridge, then folds into the context layer

Status: accepted 2026-12-29 (the Operator). Deciders: the Operator.
Section 3 of the OpenCode harness stack proposal (`opencode-harness-stack.md`).

## Context

Memory is forked today across at least five places: this workstation's `memory/` ledger, the box's
`.ledger/`, Claude Code memory volumes, `opencode.db`, and Open WebUI's Postgres memories. The
context layer (D1) needs a store location (D1a) before it exists. GitHub is desired state and
policy, never memory content; the register is a record, not a curation surface; the cloud folder
is shared but human-shaped and not machine-curated. Something must hold curated memory first, and
fold into D1a when it lands.

## Decision

A git notes repository (e.g. `nabil-becker/veronica-notes`) is the bridge store: both instances
read and write it with plain git, it carries decisions, friction, lessons and profile lines, and
it syncs the two Veronica ledgers. It is explicitly temporary: when the context layer (D1a) is
ruled into existence, the plane folds into it and the notes repo is retired or becomes its
git-facing mirror.

## Options considered

- *Context layer now* — blocked on D1a/D1b/D1c; building it first is building the thing this ADR
  is meant to unblock; rejected for now.
- *The cloud folder (tier 2)* — human-readable, but no machine-curation contract and no git
  history; rejected.
- *The register* — a signed record of what happened, wrong shape for mutable curated memory;
  rejected.
- *Stay forked (status quo)* — the two Veronicas diverge permanently; rejected.

## Consequences

Easier: one place to look; sync is ordinary git; the bridge is disposable by construction. Harder:
one more repository to pin for the box's `dev:clone` (the box's ledger notes that requirement);
the migration out of the bridge must be planned, or it calcifies.

## Change log

- 2026-12-29 proposed (draft), accepted the same day with the harness stack proposal.
