---
name: liz-doc-control
description: Front matter and review cadence for the repo's managed documents (docs/architecture/, ADRs, plans, runbooks). Use when creating, reviewing or checking one.
allowed-tools: Read, Grep, Glob
metadata:
  version: "1.0.1"
  tier: primitive
---

# Document control

Adapted from the liz stockroom's doc-control skill. Guidance for new and touched
documents; do not mass-edit existing ones to add it.

Front matter on a managed document:

| Field | Rule |
|---|---|
| `owner` | A role (`Engineer`, `Veronica`), never a personal name |
| `status` | `current`, `draft` or `superseded` |
| `last_reviewed` | ISO date of the last review |
| `next_review` | ISO date, no later than the cadence allows |
| `review_trigger` | Paths whose change makes the document due |

ADRs (`docs/decisions/`) are append-only: supersede with a new record, never
edit. A plan (`docs/plans/<topic>.md`) is deleted when its work merges,
after folding what is durable into `docs/architecture/` or an ADR.

A document is due on its trigger **and** no later than its date. Cadence:

| Document | Trigger | At least |
|---|---|---|
| `docs/architecture/*` | A change to the component it describes | Yearly |
| `docs/server-setup.md` | A node, k3s or network change | Every six months |
| `docs/README.md` runbooks | A change to the step | Yearly |
| `AGENTS.md`, `CONTEXT.md` | A ruling or change of process | Every quarter |

When checking, report each overdue or triggered-but-unreviewed document with its
path and dates.
