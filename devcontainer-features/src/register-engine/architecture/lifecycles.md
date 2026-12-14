---
owner: Veronica
class: architecture
status: current
version: 1
last_reviewed: 2026-12-12
next_review: 2027-12-12
review_trigger: devcontainer-features/src/register-engine/registerengine/**, devcontainer-features/src/register-engine/SPEC.md
---

# register-engine: data and process lifecycles

How each class of data the engine handles moves from creation to disposal, and how the things it
decides about (an entry, a fork, an anchor, a key, a type module) move between states. It follows
`liz-std-lifecycles` and `liz-view-lifecycles` and sits beside [components.md](components.md) and
[data-flows.md](data-flows.md).

The engine keeps no state of its own. The stages below are the engine's part of each class: what
it creates, checks, moves or refuses. Where the store, the key or the file belongs to a capability
Feature or to the reader, that is said, and its retention is the owner's. Anything specified
(SPEC.md) but not run by the engine today is marked **planned**. The engine's own lifecycle (its
version, release and upgrade) is in `NOTES.md` ("Version and upgrade"), not here.

People are named by role. No key, token or entry content appears here.

## Data classes

| Class | What it is |
|---|---|
| Entry | A signed sign-packet packet in a register: a body, its signature, its id |
| Anchor | A line of the reader's own configuration naming an operator key it trusts |
| Checked-signature record | The reader's file of hashes of entries whose signature was already checked |
| Type module | A capability Feature's Python module in the types folder |
| Index | A SQLite file rebuilt from a register. The library writes it (`write_sqlite`); the `index` command is **planned** |
| Change-feed cursor | The heads a reader last saw. The library computes what is new since one (`since`); the `watch` command is **planned**, and a reader keeps the cursor |

The writer's private key is not a class of the engine: it never holds one. It passes a key file's path
to `ssh-keygen`, and the key's lifecycle belongs to the capability Feature or the person who owns
it.

## Entry

```mermaid
flowchart LR
  create["Create: add signs a body<br>(or an ingest route does)"] --> store["Store: put once into a store"]
  store --> use["Use: every read checks it"]
  use --> share["Share: sync puts it in another store"]
  share --> use
  use --> archive["Archive: stays in the history"]
  archive --> destroy["Destroy: prune, then delete the line"]
```

| Stage | Where | Who acts | Notes |
|---|---|---|---|
| Create | `adapters.add` (library); the ingest routes `ingest drop` (a file) and `ingest socket` (an `add` request on a Unix socket, mode 0600, the engine's own user only) call it for a writer that cannot sign, with the route in `data.route` | A writer whose key is on the roster or is an anchor; for a route, whoever may use the route, signed as the route's key. A refused request is never signed or stored: the socket answers with the code, and a file goes to the rejects folder. When the engine is down the socket has no listener and the writer uses the drop folder | The body is checked, shown to the guard if there is one, signed with the next `seq` in the key's chain naming the heads it saw, then checked against the store before it is put. Refused when the key's chain has forked and no operator has ruled |
| Store | A store (`DirStore`, `MemoryStore`) | The engine, by `put` | Put-if-absent: a second put of the same id does nothing. Never replaced |
| Use | `core.read`, `verify` | Any reader | Every entry is checked on every read: its outcome is valid, held, refused or pruned (see the next section). Nothing a reader decides is stored back |
| Share | `adapters.sync` (library); the mirror is **planned** | A writer or reader of two stores | Only valid entries move, parents first; the guard, if any, runs on each entry the sink lacks. A ruled-out line a counted prune names is never copied on |
| Archive | The same store | None | An entry is never moved out of a register. A ruled-out line stays valid and flagged |
| Destroy | The store | An operator signs a `ruling`; an anchor signs a `prune`; then a person deletes the line | The engine never deletes. A prune is refused unless the line is in the store and ruled out. `verify` fails while a ruled-out line named by a prune is still in the store |

### Entry outcome

Each entry has one outcome per read, decided again on every read.

```mermaid
stateDiagram-v2
  [*] --> held: a parent is missing
  [*] --> refused: a check fails
  [*] --> valid: every check passes
  held --> valid: the parent arrives
  held --> refused: the parent is refused
  valid --> ruled_out: a ruling keeps the other side of a fork
  ruled_out --> pruned: a counted prune names it and the line is deleted
  valid --> pruned: a counted prune names it and the line is deleted
```

| Transition | Triggered by | Acted by | Recorded as |
|---|---|---|---|
| to refused | A failed check: `bad-format`, `too-large`, `not-canonical`, `bad-version`, `bad-field`, `bad-signature`, `refused-parent`, `bad-chain`, `unknown-key`, `wrong-principal`, `removed-key`, `not-operator`, `wrong-register`, `retired-anchor` | The reader | `Ledger.refused`: id, code, detail. `verify` exits 1 |
| to held | A parent is not known and no counted prune vouches for it | The reader | `Ledger.held`: id, the ids waited for. `verify` exits 1 |
| held to valid | The missing parent arrives, by a sync or a merge | Whoever puts it | Nothing: the next read finds it valid |
| to valid | Every check passes | The reader | `Ledger.valid`, in the register's order |
| valid to ruled-out | An operator's `ruling` keeps the other side of a fork | An operator | A `ruling` entry; the entry is flagged `ruled-out` and stays valid |
| to pruned | A prune an anchor signed, still valid, names it | An anchor, then a person deleting the line | A `prune` entry; `Ledger.pruned` |

End states: valid (kept), refused (never joins the register), pruned (gone from the store). A held
entry is not an end state: it waits.

## Fork

A fork is a key writing two different entries as the same `seq`.

```mermaid
stateDiagram-v2
  [*] --> unruled: two entries, one key, one seq
  unruled --> ruled: an operator rules
  ruled --> unruled: rulings that keep different sides, flagged ruled-twice
  ruled --> pruned: an anchor prunes the side ruled out
  pruned --> [*]
```

| Transition | Triggered by | Acted by | Recorded as |
|---|---|---|---|
| to unruled | A second valid entry with the key and the `seq` of another | The writer's key, used twice | `Ledger.forks`; flag `fork`. `verify` exits 1 |
| unruled to ruled | A `ruling` entry that has seen both sides | An operator | The `ruling`; the other side is `ruled-out` |
| ruled to unruled | Two unsuperseded rulings that keep different entries | Two operators | Flag `ruled-twice` on both |
| ruled to pruned | A counted `prune` naming the side ruled out | An anchor | A `prune` entry |

While a key's fork is unruled, `add` refuses to extend that key's chain.

## Anchor

```mermaid
flowchart LR
  active["Active: trusted for every entry"] -->|"key stolen or retired: until= added"| retired["Retired: trusted up to its checkpoint"]
  active -->|"private key lost"| active
```

| Stage | Where | Who acts | Notes |
|---|---|---|---|
| Create | The reader's anchors file | The reader | `<principal> ssh-ed25519 <base64>`; a reader should have at least two |
| Store | The reader's configuration | The reader | Never read from a store |
| Use | `core.read` | The engine | An active anchor signs as operator; only an anchor may sign a `prune` |
| Share | None | none | An anchor is the reader's own; a store never carries one |
| Archive | The same file | The reader | A retired anchor stays, so the history it signed stays valid |
| Destroy | Never in normal use | The reader | Deleting a line refuses the anchor's roster entries (`unknown-key`) and every entry after them (`refused-parent`). A lost private key is not a reason to delete the line |

## Checked-signature record

| Stage | Where | Who acts | Notes |
|---|---|---|---|
| Create | `CheckedFile` | The reader's caller | An empty set; `verify` uses none |
| Store | A file of hashes, appended by `save` | The caller | One line per entry hash |
| Use | `core.read`, `sync`, `add` | The engine | An entry whose hash is in it skips the signature check; the rest of the checks still run |
| Share | None | none | The reader's own; a store is never trusted to hold it |
| Archive | None | none | It only grows |
| Destroy | Delete the file | The caller | Safe: the cost is checking every signature again |

## Type module

```mermaid
stateDiagram-v2
  [*] --> installed: a capability Feature copies it into the types folder
  installed --> loaded: every check passes
  installed --> refused: unsafe folder, load error, no TYPES list, bad or repeated name
  loaded --> installed: the Feature is upgraded or removed
  refused --> installed: the Feature fixes it
```

| Transition | Triggered by | Acted by | Recorded as |
|---|---|---|---|
| to installed | A capability Feature's `install.sh` | The Feature, as root | A file in `types.d` |
| installed to loaded | Every `register-engine` command that needs types; each caller calls `load` | The engine | Nothing: the types are read again on each run |
| installed to refused | The folder or a module is not root's, is a symlink, cannot load, has no `TYPES` list or repeats a name | The engine | `TypesError` naming the part; `register-engine check` reports `types` not ready |
| back to installed | An upgrade or removal in the image | The Feature | The file changes |

A refused module refuses the whole folder: no type of any Feature is available until it is fixed.

## Index and feed cursor (planned commands)

Both are rebuilt or recomputed from a register and are never sources of truth.

| Stage | Index | Cursor |
|---|---|---|
| Create | `write_sqlite`, library only; the `index` command is **planned** | A reader keeps the heads it last read; `watch` is **planned** |
| Store | A SQLite file, written beside then moved over, so a reader never sees half | By the reader |
| Use | A query over the register's tables | `since(led, cursor)`: the valid entries not among the heads or their ancestors |
| Share | None | None |
| Archive | None | None |
| Destroy | Delete the file; rebuild whenever wanted | The reader discards it; heads it does not have are ignored |

## Retention and disposal

| Class | Retention | Rule | Disposal | Who gives the word |
|---|---|---|---|---|
| Entry | Kept as long as its register | The engine never deletes; a store only grows | Ruling, prune, then delete the line (above) | An operator rules; an anchor prunes; a person deletes |
| Anchor | While its register is read | Retire, never delete | Deleting the line, which refuses its history | The reader |
| Checked-signature record | None | Grows with the entries read | Delete the file | The caller |
| Type module | While its Feature is installed | Rebuilt with the image | The Feature's removal from the image | The Feature's owner |
| Index | None | Rebuildable | Delete the file | The caller |
| Change-feed cursor | None | The reader's own | Discard | The reader |

## Managed documents

This document and [data-flows.md](data-flows.md) carry the `liz-doc-control` front matter. They are
due on a change to `registerengine/` or `SPEC.md` and at least yearly. `components.md` predates it
and is left as it is.

## Register

| Class | Owner | Sensitivity | System of record | Retention | Disposal | Gap |
|---|---|---|---|---|---|---|
| Entry | The capability Feature that keeps the register | As its type: in the clear, readable by anyone who reads the store | A store (D1) | Forever, until pruned | Ruling, prune, delete | The engine has no delete command and no expiry; a line that must go depends on a person completing all three steps |
| Anchor | The reader | Public key | The reader's anchors file | Indefinite | Retire; delete only with a ruling | None |
| Checked-signature record | The reader | Hashes | A file of hashes | None | Delete | `unknown`: no compaction |
| Type module | The capability Feature | Code, trusted as the engine | `types.d` in the image | Image life | Image rebuild | None |
| Index | The caller | As the register | A SQLite file | None | Delete | **Planned** command |
| Change-feed cursor | The reader | Heads (ids) | The reader's own | None | Discard | **Planned** command |

## Sources

| Diagram or table | Rests on |
|---|---|
| Entry, outcome, fork | `registerengine/core.py` (`read`, `_decide`, `Ledger`), `registerengine/adapters.py` (`add`, `sync`, `DirStore`), `registerengine/cli.py` (`cmd_ingest_drop`, `cmd_ingest_socket`), `SPEC.md` ("Ingest routes", "Checking an entry", "Forks and rulings", "Pruning") |
| Anchor | `registerengine/adapters.py` (`load_anchors`), `registerengine/core.py` (`Anchor`), `SPEC.md` ("Anchors") |
| Checked-signature record | `registerengine/adapters.py` (`CheckedFile`) |
| Type module | `registerengine/registertypes.py` (`load`), `registerengine/cli.py` (`cmd_check`) |
| Index, cursor | `registerengine/adapters.py` (`write_sqlite`, `since`), `SPEC.md` ("The change feed") |
