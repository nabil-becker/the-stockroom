---
name: liz-view-change-flow
description: Liz's default CONTRIBUTING.md (the default view of the change-flow policy). Use with liz-std-change-flow when writing or replacing a repository's CONTRIBUTING.md. Replace it in a stack or personal layer to use other words.
metadata:
  version: "1.0.0"
  tier: experience
  uses: "liz-std-change-flow"
---

*Imported from the work Office on 2026-12-23, not yet reviewed at home; to be trimmed.*

# Change flow: the default view

This skill is a **view**: it gives the words of a `CONTRIBUTING.md`. What the guide must state is
in `liz-std-change-flow`, and it always wins. Keep everything that skill requires, and never drop
an item to shorten the guide.

`CONTRIBUTING.md` (beside this file) is the default guide. It meets every item of
`liz-std-change-flow` 1.0.0 once its `<...>` placeholders are filled.

## Using the default

1. Copy `CONTRIBUTING.md` to the repository's root.
2. Fill every `<...>` in **In This Repository** with the repository's own answer: its checks by
   name, the paths that are deployed state (or "none"), the operator's actions, where the ledger
   and the redact list are kept. Leave no placeholder.
3. Add the repository's own rules to that section. Do not change a rule above it.
4. Check the result with `checklist.md` from `liz-std-change-flow`.

## Replacing it

A stack's repository layer or a person's own layer may replace this skill
(`[skills/liz-view-change-flow] @replace` with its own `body:text`, and its own files) to give a
guide in other words, another order, or a lane-based flow on one trunk. A layer that replaces it
should start its body with a front matter (`name`, `description`), because `@replace` drops this
one. The replacement still meets `liz-std-change-flow`.

## Style

- Plain, short sentences. Tables for who does what.
- Roles, never a person's name. The operator is a role.
- Say time outright ("before it merges"), never "soon".
