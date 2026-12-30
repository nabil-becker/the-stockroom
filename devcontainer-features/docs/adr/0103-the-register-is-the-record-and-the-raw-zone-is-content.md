# The register is the record, the raw zone is content, Loki carries labels

Status: accepted 2026-12-29 (the Operator). Deciders: the Operator.
Section 2 of the OpenCode harness stack proposal (`opencode-harness-stack.md`).

## Context

Three stores will hold copies of session data once the OpenCode stack lands: the register (signed
`conversation` entries, names guarded), a lakehouse raw zone in R2 (content, names and all,
retention-bounded), and Loki (already running, already holding OpenBao audit). Without an explicit
rule for which is the record, the pipeline accretes two informal truths and neither is checkable.
Loki label cardinality is also unbounded if session identifiers become labels.

## Decision

The register is the record. The raw zone is content: personal, SSO read-gated, TTL-bounded (bound
by ruling 9, 90 days), and never feeds the register directly; curation extracts, it does not copy.
Loki carries labels (`harness`, `node`, `kind`) and structured metadata (never the session id as
a label); lines are content-free and short-retention. Nothing reads Loki for truth; dashboards
count, they do not recall.

## Options considered

- *Loki as the system of record* — loses signatures, name guard and retention control; rejected.
- *The raw zone as the record* — every consumer would inherit names permanently; rejected.
- *Register only, no raw zone* — curation and datasets have nothing to read; rejected.

## Consequences

Easier: verification (`verify` on the register stays meaningful); retention becomes a lifecycle
rule, not a policy debate; personal-data exposure windows shrink to the TTL. Harder: the relay is
critical path for the record of OpenCode sessions; its failure mode must buffer, not drop (P2 of
the proposal's slice 2).

## Change log

- 2026-12-29 proposed (draft), accepted the same day with the harness stack proposal.
