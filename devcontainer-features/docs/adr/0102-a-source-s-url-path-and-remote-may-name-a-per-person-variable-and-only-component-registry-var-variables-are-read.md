# ADR-0102: A source's url, path and remote may name a per-person variable, and only COMPONENT_REGISTRY_VAR_ variables are read

| | |
|---|---|
| **Status** | accepted |
| **Date** | 2026-12-18 |
| **Deciders** | the Operator (decisions of 2026-12-18 on the-stockroom#224) |

## Context

A team commits one layer list (ADR-0099) and wants each person's own layer in it: the same
entry, but `https://git.example.invalid/people/<handle>/registry.git` for each person. Today each
person writes their own drop-in (`registry.d/*.local.yml`) with the URL spelt out, which repeats
the entry and drifts. The who-you-are path (`COMPONENT_REGISTRY_WHOAMI`, ADR-0074) already says
which layers apply and who writes outputs (ADR-0100); reusing a segment of it for a URL would give
that setting a third meaning. Expanding the whole environment would let a committed file read
`GH_TOKEN` or any other secret into a URL, a log line or `explain`.

## Decision

- **Where.** In a source's `url`, `path` and `remote` only, `${COMPONENT_REGISTRY_VAR_<NAME>}`
  (`NAME`: upper-case letters, digits and `_`) is replaced by that setting's value. `branch`, `tag`
  and `commit` never expand: a `${` there refuses the list (a per-person branch is another
  feature). `${COMPONENT_REGISTRY_VAR_...}` in any other source key is refused too, so it is never
  taken literally by mistake. A `$NAME` without braces is plain text, as before.
- **Which variables.** Only names with the prefix `COMPONENT_REGISTRY_VAR_`. A `${...}` naming any
  other variable (`${HOME}`, `${GH_TOKEN}`), a malformed name, a `${NAME:-default}` form or an
  unclosed `${` refuses the list with `file:line`; it is never silently empty, and no other
  variable is ever read, so its value cannot appear anywhere.
- **Where a value comes from.** Each variable is read like `COMPONENT_REGISTRY_WHOAMI`: the task
  variable, the root `.env`, `.devcontainer/.env`, then the environment; never a committed file.
  It is a setting of its own, not a segment of the who-you-are path.
- **What a value may be.** One path segment: letters, digits, `.`, `_` and `-`; not empty, `.` or
  `..`, no `/`. Anything else refuses the list, naming the variable and where it came from but
  never the value (it may be a secret pasted by mistake).
- **Unset.** A source whose variable is not set (or set empty) is not fetched: `resolve` says
  `not fetched (COMPONENT_REGISTRY_VAR_X is not set)`, records the state `not-fetched` in the
  view's `layers.tsv`, and goes on with the other layers. When the layer or source is
  `required: true`, resolve fails and the view is left as it was, like any required source never
  fetched.
- **Shown.** `layers.tsv` gains two columns: `expanded` (the expanded fields, a URL's user
  information masked) and `vars` (where each value came from). `explain` shows both on the
  layer's line; `dcf-registry version` lists every source with a variable, expanded or not
  fetched and why.
- **Copies.** Expansion happens when the list is loaded, before the pin is made, so the pin and
  the source get the expanded value. A changed value is another pin: the old copy is dropped and
  the new source fetched, never mistaken for the old person's layer.

## Options considered

### Option 1: `COMPONENT_REGISTRY_VAR_*` settings in url, path and remote (chosen)

One committed entry serves everyone; a committed file can read only variables made for it; each
value is a single segment, so it cannot change a host or climb out of a folder.

### Option 2: a segment of the who-you-are path

No new setting, but `WHOAMI` already means "which layers apply" and "who writes outputs"; a third
meaning would couple a person's place in the registry to their repository names.

### Option 3: expand any environment variable

Most flexible, but a committed layer list could pull `GH_TOKEN` into a URL, a log or `explain`.

### Option 4: one drop-in per person

Works today (ADR-0099) and stays possible, but repeats the entry in every drop-in.

## Consequences

- A team's list can carry `url: https://git.example.invalid/people/${COMPONENT_REGISTRY_VAR_HANDLE}/registry.git`
  once; each person sets `COMPONENT_REGISTRY_VAR_HANDLE` in their git-ignored `.env`.
- A person who has not set it still gets every other layer, and `version` and `explain` say what
  is missing.
- Expansion needs component-registry 2.7.0. An older pin passes the text literally to the source,
  whose fetch fails: the layer is not read (or a required one stops resolve). Keep such sources
  out of a committed list until every container runs 2.7.0.

## Change log

| Date | Change |
|---|---|
| 2026-12-18 | First draft and accepted with component-registry 2.7.0 (the-stockroom#224). |
