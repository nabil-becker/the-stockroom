# ADR-0099: The layer list may be several files, so personal layers stay out of a committed file

| | |
|---|---|
| **Status** | accepted |
| **Date** | 2026-12-04 |
| **Deciders** | the Operator |

## Context

The component-registry Feature reads one layer list, `.devcontainer/registry.yml` (option
`registryFile`, `COMPONENT_REGISTRY_FILE`). ADR-0063 makes that list shared and committed (tier 1
of ADR-0045) and keeps everything per person, such as `COMPONENT_REGISTRY_WHOAMI`, out of
committed files. A person who wants their own layers (the stockroom's skills, say) in a company
repository today has to edit that committed file or point `COMPONENT_REGISTRY_FILE` at a private
copy of it, which then drifts from the repository's list.

## Decision

The layer list is the concatenation of several files, lowest first:

1. the `registryFile` (when it is there);
2. every `*.yml` and `*.yaml` file directly in `registry.d/` beside it (by default
   `.devcontainer/registry.d/`), in byte order of their names; dotfiles and subfolders are not read;
3. the same files of each folder in `COMPONENT_REGISTRY_DIRS` (colon-separated, absolute or
   repository-relative, found like every other setting), in the order given; a folder that is
   not there is skipped.

- Every file has the existing `layers:` grammar. Their layers are appended, so a later file's
  layers are higher; locks, specificity and every other merge rule are unchanged. A drop-in may be
  empty; the `registryFile` keeps its rule (a `layers:` key).
- A `registryFile` that names a folder is the whole list (its files, the same order); no
  `registry.d` is read then.
- Drop-ins alone are a list; with no file anywhere the error names the file and the folder.
- A layer id is unique across all files: a second one is refused (exit 2) with both files and
  lines named.
- Every message about the list, `resolve`'s first line and `explain`'s layer lines name the file
  a layer came from (a `list` column in the view's `layers.tsv`); `version` and `layer-list` list
  every file read.
- Personal drop-ins are named `*.local.yml` and git-ignored: in a clone through
  `.git/info/exclude`, or for everyone through a committed `.gitignore` line when the repository's
  owner agrees (the stockroom and the collection have it). They are per person, like `.env`; a
  `COMPONENT_REGISTRY_DIRS` folder is the person's own (tier 3 when it is on a personal folder).

`resolve` already reads the list on every run and keys each layer copy by its source's pin, so
there is no list fingerprint to widen: a drop-in added or removed takes effect at the next
`resolve`, and the copies of a removed layer are deleted as before.

## Options considered

### Option 1: a `registry.d` folder beside the list, plus `COMPONENT_REGISTRY_DIRS` (chosen)

The drop-in convention people know from `/etc/*.d`. The committed list stays untouched; a person
adds one git-ignored file. `COMPONENT_REGISTRY_DIRS` costs a few lines and lets a person keep
one set of personal lists for every repository (on a volume or mount the container sees) without
touching any of them, which is the case of a company repository with no list at all.

### Option 2: only `registry.d`

Simpler, but every repository needs its own personal file and ignore entry. Lost because the
owner's use case is many company repositories.

### Option 3: an `include:` key in the layer list

Needs the committed file to name the personal one, and a grammar change. Lost on both.

### Option 4: a second setting, `COMPONENT_REGISTRY_PERSONAL_FILE`

One extra file only, no ordering among several, and no team drop-ins. Lost on flexibility.

## Consequences

- A person adds layers above a repository's without a commit; a repository can split its own
  list into committed drop-ins too.
- A drop-in cannot remove or reorder a committed layer; it can only add higher ones, which win.
- With `COMPONENT_REGISTRY_DIRS` set, a repository with no list of its own resolves the person's
  layers alone, so the participant hands them to agents there too.
- Using drop-ins needs component-registry 2.5.0 or later: release the Feature, bump the
  consumer's pin, then add the files. An older Feature ignores them.

## Change log

| Date | Change |
|---|---|
| 2026-12-04 | First draft and accepted with component-registry 2.5.0. |
