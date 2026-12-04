# ADR-0100: The registry writes text file outputs merged from its layers, but never over a file it did not write

| | |
|---|---|
| **Status** | accepted |
| **Date** | 2026-12-04 |
| **Deciders** | the Operator |

## Context

The component-registry Feature (ADR-0063) delivers skills, agent definitions and vendor templates
(ADR-0077). A personal instructions file, such as an `AGENTS.md` that Copilot CLI reads as
`$COPILOT_HOME/copilot-instructions.md` and Claude Code as a user rule, has no way through it: a
template with `for: once` renders a file, but the adapters copy only skill folders, so the file
goes nowhere. The Operator wants to distribute such a file generically, from the same layers, to
every container, without ever overwriting a file the person wrote.

## Decision

The layer list gains a top-level `outputs:` key (in any of its files, ADR-0099; a drop-in may
hold only `outputs:`):

```yaml
outputs:
  - file: AGENTS.md                              # relative path inside each layer copy
    to: $COPILOT_HOME/copilot-instructions.md
    layers: [company, personal]                  # optional
    heading: false                               # optional, default true
```

- **Contributors.** Every layer that applies to the who-you-are path (`at` is the path or an
  ancestor, the rule templates use) and has the file, lowest first; several sources of one layer
  under one heading. The built-in base layer never contributes. `layers:` filters and never
  reorders. A namespaced layer (ADR-0073) contributes only when `layers:` names
  it, since its text would reach the person's home unasked.
- **Merge.** Like stacked `text` values: `## Layer <id>`, a blank line, the file's text (trailing
  newlines dropped), blocks one blank line apart, one final newline; no heading when the output or
  the layer says `heading: false`.
- **Text only.** A regular file (no symlink), at most 256 KiB (the template cap), no NUL byte, valid
  UTF-8; otherwise that layer's file is skipped and reported, never fatal.
- **Target.** `to` is `~/`, `$NAME/` or `${NAME}/` followed by literal segments of letters, digits,
  `.`, `_`, `-`, none starting with `.` or `-`. `NAME` is `HOME`, `COPILOT_HOME`,
  `CLAUDE_CONFIG_DIR`, `XDG_<X>_HOME` or `COMPONENT_REGISTRY_OUTPUT_<X>`, read from the environment
  and absolute. So the target is lexically below that root, never `..`, never a hidden folder
  (`~/.ssh`, `~/.bashrc`). Anything else, an unset variable, or a second output to the same target
  skips that output and is reported.
- **Ownership.** `outputs.tsv` in the state folder records target, sha256, spec and time of each
  file written. The registry writes a target that is absent or that it wrote and is unchanged
  (same sha256); a file already holding the merged bytes is adopted (a lost state volume). A file
  it did not write, or one edited since, is left and reported; deleting it hands it back. When no
  layer gives the file, or the output is gone from the list (or now points elsewhere), an
  unchanged owned file is removed and an edited one is left and disowned. An output skipped only
  for this run (an unset variable) keeps its record. Writes are a temporary file in the target's
  folder and a rename, mode 600.
- **When.** At the end of `resolve`, under its lock, so the hand-over, `refresh`,
  `/registry-refresh` and each participant start refresh outputs along with skills. Only a resolve
  for the person's own path (the who-you-are setting, `/` when unset) writes; one for another
  path (`--as`, an agent's `registry-path`) records "not written". `explain outputs` shows each
  output, its target, state and reason and every layer copy's part.
- **Trust.** A committed list's `outputs:` is no new trust boundary: the repository's devcontainer
  already runs its own commands. The target rule still keeps obvious dangerous files out.

## Options considered

### Option 1: an `outputs:` key with an ownership record (chosen)

Generic, explainable, and safe for files the person keeps by hand.

### Option 2: render it with a `for: once` template and teach each adapter to copy it

Ties a plain file to Jinja and to every vendor adapter; a new target means a new adapter.

### Option 3: always overwrite the target

Simple, but loses a person's own `CLAUDE.md` or Copilot instructions on the first resolve.

### Option 4: expand any environment variable in `to`

`$PATH`, `$PWD` or a variable a repository sets could point anywhere; the allowlist keeps targets
in the person's configuration folders.

## Consequences

- One file in a layer reaches every CLI that reads a plain instructions file, from the same
  layers and precedence as skills.
- A person's file at a target wins until they delete it; `explain outputs` says so. For Claude
  Code a user rule (`$CLAUDE_CONFIG_DIR/rules/<name>.md`) sits beside their `CLAUDE.md`, so the
  two never collide.
- Each container has its own state volume, so a file another container wrote looks foreign and
  is left unless it holds the same bytes.
- Outputs need component-registry 2.6.0. 2.4.0 and older refuse the `outputs:` key in
  `registry.yml` but do not read `registry.d`, so put outputs in a drop-in while an older pin is
  in use.

## Change log

| Date | Change |
|---|---|
| 2026-12-04 | First draft and accepted with component-registry 2.6.0. |
