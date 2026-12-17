---
name: liz-friction
description: What to record, and where to send it, when a rule, skill, check or tool gets in the way of real work. Use whenever a requirement is unclear, too costly, missing, wrong, unchecked or needs tooling this repo lacks.
allowed-tools: Read, Grep, Glob
metadata:
  version: "1.0.1"
  tier: primitive
---

# Friction

Adapted from the liz stockroom's friction skill, without the liz Practice. A
workaround does not remove friction: record the friction and the workaround.
`chronicle` mines a whole session for it; this skill is the rule for one report.

| Kind | What happened |
|---|---|
| `unclear` | The rule reads more than one way |
| `too-costly` | Meeting it costs far more than the risk it addresses |
| `missing` | Something should be a rule and work suffered without it |
| `wrong` | The rule asks for the wrong thing |
| `no-check` | It can't be checked, or its check passes or fails wrongly |
| `tooling-gap` | Meeting it needs tooling we don't have |

Each report: `target` (file, skill or tool), `kind`, `cost` (time or dollars),
`what`, and optionally `suggestion`. No secrets, credentials or personal details.

Where it goes: the entry's `Friction:` line in `docs/ledger.md`; a repo-owned
cause is then fixed in `.devcontainer/`, the Taskfile or docs (AGENTS.md
"Repository model"). Friction about the seed is tagged `seed`. Never edit a
rule or principle to get past it: raise it in an issue (`ledger-review`).

Lane: if a stack that met the old rule could fail the new one, the change needs
the Engineer's ruling; wording, checklist and check fixes do not.
