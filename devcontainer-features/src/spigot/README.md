
# spigot (the register type for what an agent says at the end of a unit of work) (spigot)

A capability Feature for register-engine: the spigot register type, on the engine's log. One kind, entry, with the fields asked, out, evidence, friction and resources (text and ids only) and the route the engine records (data.route: drop now, socket later). An entry that looks like a credential or an email address is refused before it is signed. Installs the type into register-engine's types folder and its Taskfile; keeps no state and starts nothing.

## Example Usage

```json
"features": {
    "ghcr.io/nabil-becker/devcontainer-features/spigot:1": {}
}
```

## Options

| Options Id | Description | Type | Default Value |
|-----|-----|-----|-----|
| installTaskfile | Install this Feature's Taskfile into /usr/local/share/go-task/includes.d so its tasks appear under spigot: in a root Taskfile that includes /usr/local/share/go-task/features.yml (the go-task Feature). | boolean | true |

## How it fits

```text
  an agent, at the end of a unit of work
        |  writes {"kind": "entry", "data": {...}} as a *.json file into a drop folder
        v
  register-engine ingest drop: checks the entry against the spigot type, signs it, records data.route
        |  types.d/spigot.py (this Feature)
        v
  a store the user chose: a git folder (the default), a web endpoint, a bucket
```

| Data | Where it lives | Storage tier |
| --- | --- | --- |
| The spigot type | `/usr/local/lib/register-engine/types.d/spigot.py`, in the image | none (rebuilt with the image) |
| Entries | the store the user chose, kept by the writer's own tooling; this Feature keeps none | 1 git for the default store; the others are the sink's own |

Tiers are the four of this collection's ADR 0045 (`docs/adr/`): 1 git, 2 shared folder, 3 personal folder, 4 working set (rebuildable only).

Used in: none yet

## What it installs

A capability Feature for [register-engine](../register-engine): the `spigot` register type, on the
engine's `log`. It installs one file, `/usr/local/lib/register-engine/types.d/spigot.py` (root-owned,
0644), and its Taskfile. It starts nothing, keeps no state, downloads nothing and so has no checksum to
verify. If register-engine is not installed yet when this Feature is, the folder is created; the
engine leaves what is in it alone.

## The entry

One kind, `entry`, the end-of-a-unit-of-work record. Its `data`:

| Field | Type | Meaning |
| --- | --- | --- |
| `asked` | text, required | what was asked, in the asker's terms (an issue id, a one-line request) |
| `out` | text, required | what came out, with ids (PR, commit, file) |
| `evidence` | text, required | how a reader checks it: ids and commands |
| `friction` | text, required | what got in the way, or `none` |
| `resources` | text, required | what it cost in dollars at list price, or `not measured` and why |
| `route` | `drop` or `socket`, optional | how the entry arrived; the engine sets it (`ingest drop` records `drop`) |

Each text is non-empty and at most 8000 characters; a missing or unknown field is refused
(`bad-field`). A file dropped with `route` naming another route is refused by the engine before the
type sees it.

**Text and ids only, never secrets.** An entry is stored in the clear and merged to other stores. The
type refuses a text that looks like an email address, a private key, a GitHub, chat or cloud token, a
JSON web token, a bearer token, a password in a URL, or `password`, `secret`, `token` or `api_key`
assigned a value. The refusal names the field and the shape, never the text. It is a guard on common
shapes, not a promise that nothing slips by (a value assigned to `password:` is refused even when
it is harmless): the writer still leaves secrets out, and the store's own commit check (for a git
folder, the repository's pre-commit redact check) runs on the stored entries.

## Options

- `installTaskfile` (default `true`): install `spigot.yml` into the go-task includes folder. Turn it off
  when nothing in the container runs `task`.

## State

None. The Feature owns no volume and no environment variable.

## devcontainer.json

```jsonc
"features": {
  "ghcr.io/nabil-becker/devcontainer-features/register-engine:0": {},
  "ghcr.io/nabil-becker/devcontainer-features/spigot:1": {}
}
```

## Check that it works

```sh
register-engine types
```

prints a line for `spigot`, from the `spigot` Feature. `task spigot:example` prints an entry file to
fill in; a file saved as `*.json` in the drop folder of `register-engine ingest drop ... --type spigot`
is checked, signed and stored.

## Pairs with

Needs [register-engine](../register-engine) to read, check and store entries (the type is inert
without it). The `spigot` skill (`skills/spigot`) tells an agent when and how to write one.

## Tasks

- `spigot:version`: the line `register-engine types` prints for the type.
- `spigot:example`: a valid entry file to copy and fill in.

## Limits

- The type checks one entry; it cannot say two entries belong together. There is no `project`.
- Only the `drop` and `socket` routes are allowed. The socket route is not built in register-engine yet.
- Tightening a check changes what stored entries mean (they are checked again on every read): loosen
  or add fields, never tighten what has been written.
- The guard is shape-based. It misses a secret in a shape it does not know.

## Why it exists

No similar Feature is published elsewhere; it is the stockroom's own record of agent work, kept as a
register so entries from many agents merge without conflicts.

## Version and upgrade

The version is that of this Feature's `devcontainer-feature.json`; pin a major (`spigot:1`). An
upgrade replaces the module; entries already stored are checked again by the new one.

## Changes

### [1.0.0] - 2026-12-14

- New Feature: the spigot register type for register-engine (entry: asked, out, evidence, friction, resources; text and ids only, data.route drop or socket), with a guard that refuses text that looks like a credential or an email address. Action: none; add the Feature after register-engine.

The full history is in [CHANGELOG.md](https://github.com/nabil-becker/the-stockroom/blob/main/devcontainer-features/src/spigot/CHANGELOG.md).

---

_Note: This file was auto-generated from the [devcontainer-feature.json](https://github.com/nabil-becker/the-stockroom/blob/main/devcontainer-features/src/spigot/devcontainer-feature.json).  Add additional notes to a `NOTES.md`._
