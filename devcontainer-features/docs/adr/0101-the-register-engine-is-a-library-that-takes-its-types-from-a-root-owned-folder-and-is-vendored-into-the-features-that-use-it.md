# ADR-0101: The register engine is a library that takes its types from a root-owned folder and is vendored into the Features that use it

| | |
|---|---|
| **Status** | proposed |
| **Date** | 2026-12-12 |
| **Deciders** | the Operator; proposed by the register-engine audit (story 75) |

## Context

ADR-0062 moved register-engine here from AOF and gave it, and sign-packet's library, a copy per
Feature. It did not record the engine's other boundaries, which the code already keeps: where a
register type comes from, who may supply one, how a Feature that needs the engine gets it, and what
the engine does and does not do. The next change adds a type and routes to the engine
(story 75), so those boundaries need a decision on record, not only a README.

The engine reads and checks registers of signed entries from writers that are not trusted. A
register type supplies the per-kind checks an entry must pass, so a module that gives a type runs
inside the engine's process with the engine's trust. The one capability Feature in this collection,
facilitator, supplies the `conversation` and `audit` types (`types.d/facilitator.py`) and carries
its own copy of the engine (`src/facilitator/registerengine/`).

The README says "ADR 0045" for the four storage tiers. That is this collection's ADR-0045
(`docs/adr/`), not an AOF record; AOF's ADR numbers clash with ours, and the moved text names its
own "AOF ADR nnnn" (ADR-0062).

## Decision

**Types come only from a root-owned folder.** The engine takes a register type from
`/usr/local/lib/register-engine/types.d/<feature>.py` and from nowhere else: not the environment,
the working folder or a store. The folder, each module in it, and every folder above it and above
the engine's library up to `/` must be owned by root and writable by no one else; a symlink is
refused, and the refusal names the part that fails. The installed types are read by an isolated
process (`python3 -I`). A folder handed to the library explicitly, in a source tree or a test, may
be the user's own. Two modules giving one type name are refused, not merged. `kinds` is required
wherever an entry is parsed, so `{}` ("unchecked") is always said on purpose.

**Each Feature that needs the engine carries a verbatim copy of it.** A Feature's install may not
rely on a sibling Feature's files (ADR-0062), so a Feature that uses the engine as a library, today
facilitator, holds a copy of `src/register-engine/registerengine/` and installs it into its own
folder. `task registerengine:check` (in lint) fails when a copy differs from `src/register-engine`;
`task registerengine:sync` refreshes the copies. The copy follows the same rule as the signing
library's. A change to the engine reaches a carrying Feature only when the copy is synced and that
Feature is released.

**The engine is a library and a read command, not a service.** It reads, checks, stores, syncs,
mirrors and indexes registers; it knows one type, `log`; its command only reports (`version`,
`check`, `setup`, `types`, `verify`). It keeps no state, no keys and no store. The commands that
write, and every other type, belong to capability Features, which keep their own volumes, keys and
anchors. The engine runs no daemon, takes no network connection and downloads nothing.

**"ADR nnnn" in the engine's docs names this collection's records.** The register-engine README and
NOTES say "this collection's ADR 0045"; a record of AOF's is written "AOF ADR nnnn".

## Options considered

### Option 1: a root-owned types folder, a verbatim copy per Feature, library-only scope (chosen)

A type's code is trusted like the engine's, so who may place it is the control: only root can.
Each Feature installs alone, and a lint check keeps the copies in line. The engine stays small and
holds nothing a capability Feature must also protect.

### Option 2: take types from the working folder, an environment variable or the store

Easy to try a type out. It lost because anyone who can write the folder, the environment or a
store could then run code in the engine's process, and a store is written by writers that are not
trusted.

### Option 3: one installed engine that Features depend on

One copy only. It lost for the reason in ADR-0062: a Feature's install must not rely on another
Feature's files, and Envbuilder ignores `dependsOn`.

### Option 4: the engine also writes, serves or syncs on a schedule

One place for everything a register needs. It lost because the commands that write need a Feature's
keys, anchors and policy, which the engine does not and should not hold, and a service would give
the engine state to keep.

## Consequences

- A new type is a module in a Feature that installs it into `types.d/` as root; the spigot's type
  and routes are added that way, not by changing the engine.
- Facilitator's copy has to be re-synced and released after each engine change; the lint check
  says when it is stale.
- Because a module is trusted like the engine, a Feature that installs one is trusted like the
  engine too. Nothing narrower is promised.
- The engine alone can verify a register; it cannot keep one. Anyone who wants to write needs the
  capability Feature.

## Change log

| Date | Change |
|---|---|
| 2026-12-12 | First draft, proposed. |
