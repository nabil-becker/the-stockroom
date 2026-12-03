# ADR-0097: A source may be a folder of Agent Skills, checked against the specification, and its skills keep their own names

| | |
|---|---|
| **Status** | accepted |
| **Date** | 2026-12-03 |
| **Deciders** | the Operator |

## Context

The component registry (ADR-0063) reads only `*.layer` files from a source's copy, and a
`files = @dir <folder>` line copies a folder from the same copy. A skill published as an Agent
Skills folder ([specification](https://agentskills.io/specification): a folder with a `SKILL.md`
whose front matter `name` equals the folder name, and a `description`) therefore needs a `.layer`
file written next to it, which a third-party repository does not have. The case in hand is
`tt-a1i/archify` (Apache-2.0, about 25 MB, the skill in its `archify/` folder).

ADR-0073 decision 4 puts a public or community source in a namespace, and a namespaced skill is
handed over as `<ns>--<name>`, which is not a valid Agent Skills name. The layer list's YAML
parser refuses unknown keys, so any new key breaks versions that are already pinned.

## Decision

A source takes `format: layer` (the default, unchanged) or `format: skills`. With `skills` the
copy root is one skill when it holds a `SKILL.md`, named after the last segment of the source's
`path` (or `remote`); otherwise each direct subfolder holding a `SKILL.md` is one. Each is checked
against the specification: `name` 1-64 characters of `a-z`, `0-9` and `-`, no leading, trailing
or consecutive `-`, equal to the folder name; `description` 1-1024 characters. A skill that fails
is skipped with a warning and recorded in `meta/problems.tsv`; it never stops `resolve`.

Each valid skill becomes a generated line `[skills/<name>] files:value = @dir <folder>` of its
layer, at the layer's `at`. It keeps its own name: it is not namespaced and is delivered as
`<name>`. To keep ADR-0073's guarantee that a namespaced layer cannot reach the Operator's own
components, `format: skills` is refused in a layer with `namespace`; listing such a source in an
un-namespaced layer is the Operator's explicit choice to add its skills to their own set, pinned
by commit, tag or hash.

The key is valid on `git`, `path`, `cloud-folder` and archive `http` sources, refused on `db` and
plain `http`. It ships as component-registry 2.3.0 (minor: a new optional key).

## Options considered

### Option 1: a `format: skills` source key (chosen)

The repository is used as published; the existing merge, `explain`, offline fallback and
hand-over are reused through one generated line per skill. Old versions refuse the key, which is
why the consumer must bump the Feature first.

### Option 2: let `files = @dir` reach another source

A hand-written `.layer` in the Operator's own layer pointing into the archify source. Lost: it
crosses the boundary between sources that every other rule relies on (each line's layer and
copy), and it still needs a `.layer` per skill.

### Option 3: deliver the skills namespaced (`<ns>--<name>`)

Isolates the source as ADR-0073 does, but the delivered name is not a valid Agent Skills name and
differs from what the skill's own documentation calls it. Lost; whether namespaced skills should
become spec compliant is a separate decision.

### Option 4: vendor the skill into a layer repository

Copies 25 MB into a repository the Operator maintains and loses the upstream pin. Lost on cost.

## Consequences

- A published skill repository joins a layer with one source entry and a pin.
- Its skills share the Operator's namespace: a skill of the same name in another layer merges with
  it by layer order, as any skill does; the Operator chooses what to list.
- A skill's `SKILL.md` is copied as published; a higher layer can add files but its front matter
  values are not written into it unless it also gives a `body`.
- A layer list that uses `format` needs component-registry 2.3.0 or later: release the Feature,
  bump the consumer's pin, then add the layer.
- A namespaced layer cannot list a skills folder yet. Allowing it waits on the separate decision
  to make namespaced names spec compliant; it can be added then without changing this one.

## Change log

| Date | Change |
|---|---|
| 2026-12-03 | First draft. |
| 2026-12-03 | Accepted by the Operator; namespaced skills folders left for later. |
