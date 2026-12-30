# The lockbox never reaches Loki

Status: accepted 2026-12-29 (the Operator). Deciders: the Operator.
Section 2 of the OpenCode harness stack proposal (`opencode-harness-stack.md`); retires the
"lockbox cannot reach Loki" friction.

## Context

The lockbox is the restricted orchestrator: it runs `task dev:*`, reaches the network only through
the allowlist, and spawns child containers for the real work. The OpenCode stack puts
`opencode serve` inside it. Sessions must produce a record; the observability stack lives on the
homelab cluster; the relay must not be reachable from inside the box, or the box's egress rules
become theatre. Any push from the lockbox to Loki directly would also couple every session to a
network dependency the lockbox is not allowed to have.

## Decision

The lockbox has no route to Loki. Sessions sign locally into the register; the relay runs outside
the lockbox on the node, reads register stores and harness databases by copy-on-read, and ships
to Alloy. The lockbox's only outbound path for records stays the register on local disk.

## Options considered

- *Lockbox pushes to Loki directly* — breaks egress discipline and couples sessions to the
  pipeline; rejected.
- *Sidecar inside the lockbox* — a second process with its own credentials inside a restricted
  boundary; its compromise is the lockbox's compromise; rejected.
- *Do nothing (opencode.db only)* — the record never reaches anywhere; rejected.

## Consequences

Easier: egress stays a closed set; a lockbox restart is a non-event for the pipeline; the relay is
the single audited seam for harness data leaving the machine. Harder: two hops instead of one; the
relay is now the availability frontier for observability (buffer and alert, per the proposal's
slice 2).

## Change log

- 2026-12-29 proposed (draft), accepted the same day with the harness stack proposal.
