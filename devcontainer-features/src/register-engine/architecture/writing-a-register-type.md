# register-engine: writing a register type

How a capability Feature gives the engine a register type. The worked example is the facilitator's
`conversation` type, `src/facilitator/types.d/facilitator.py`. The rules the engine enforces on the
folder and the module are in `NOTES.md` ("Types") and `SPEC.md` ("Register types"); this guide is
the how-to. Parts the engine does not use yet are marked **planned**.

## What a type is

A type says three things about a register's entries:

- **What they may say**: its kinds, each with a check of the kind's `data`.
- **What they add up to**: `project`, which turns the read register into state and flags.
- **How they are shown**: `views`, `index` and `render` (planned: see "The hooks").

The engine already checks everything else (format, register name, signature, chain, parents,
roster, anchors; SPEC.md, "Checking an entry"). A type never repeats those checks and cannot
weaken them. `roster`, `ruling` and `prune` belong to every register and are checked by the engine
first, so a type's kind of the same name is never consulted.

## The hooks

`RegisterType` (`registerengine/registertypes.py`, lines 42-54) is a frozen dataclass. Only `name`
is required.

| Field | Type | What it is for | Used by the engine today |
|---|---|---|---|
| `name` | `str` | The type's name, matching `core.REGISTER_RE`; unique across every module. | `load` refuses a bad or repeated name; `verify --type`, `types`. |
| `kinds` | `dict[str, Callable[[dict], None]]` | Kind name to a check of that kind's `data`. Raises `core.Refused("bad-field", ...)` when wrong; returns nothing when right. `{}` means unchecked on purpose. | Every parse, sign, read, sync and add (`core.check_kind`). Frozen when accepted. |
| `views` | `str` | SQL (`CREATE VIEW ...`) run after the index's own tables exist. | **Planned.** `adapters.write_sqlite(led, path, views=...)` takes it; no engine command passes it yet. |
| `description` | `str` | One line for people. | `register-engine types`. |
| `project` | `Callable \| None` | `ledger -> (state, flags)`: what the entries add up to. `flags` maps an entry id to the reasons it is shown to a person. | `register-engine verify` merges its flags into the report. The state is for the capability Feature's own commands. |
| `index` | `Callable \| None` | `(sqlite connection, ledger) -> None`: extra tables beside the engine's own. | **Planned.** Fits `write_sqlite(..., extra=...)`; no engine command calls it yet. |
| `render` | `Callable \| None` | `ledger -> Markdown`, in place of the entry-by-entry view. | **Planned.** Nothing in the engine calls it yet. |
| `outside_git` | `bool` | The register's store must not be inside a git repository. | Shown by `register-engine types`. The engine does not enforce it; the Feature that makes the store does. |
| `feature` | `str` | Which Feature gives the type (default `register-engine`). | `register-engine types`. |

A hook that is not yet called is still safe to fill in: it is part of the type's contract, and
the commands that call it will find it there.

## Steps

### 1. Decide the kinds

List what a writer may say, one kind per fact, and who may say it. The facilitator's
`conversation` has six: `thread`, `message`, `route`, `status`, `notice`, `continue`. Do not
name a kind `roster`, `ruling` or `prune`: the engine's own check wins and yours never runs.

Put the shape of each kind's `data` in the module's docstring, with who writes it, as
`facilitator.py` does ("by facilitator", "by a member"). It is the type's only schema.

### 2. Write one check per kind

A check takes the kind's `data` dict and returns nothing. It raises
`core.Refused("bad-field", what)` when `data` is wrong. Both examples below are from
`facilitator.py`.

```python
def _need(ok, what: str) -> None:
    if not ok:
        raise core.Refused("bad-field", what)

def _continue(d: dict) -> None:
    _need(set(d) == {"thread", "upto"}, "continue: thread, upto")
    _id(d, "thread", "continue")
    _id(d, "upto", "continue")
```

- **Close the field set.** `set(d) <= {...}` (optional fields) or `set(d) == {...}` (all required)
  first, so an unknown field is refused, not carried.
- **Check each value's type and bounds.** Remember `bool` is an `int`; `_hops` excludes it
  explicitly.
- **A check sees one entry.** It has no access to the register, so it cannot say "this thread
  exists". That belongs to `project` (step 3). It runs on every read, so keep it cheap and free of
  I/O.
- **Name the failing field in `what`.** It reaches the person reading a `verify` report.

Then map kinds to checks:

```python
KINDS = {"thread": _thread, "message": _message, "route": _route, "status": _status,
         "notice": _notice, "continue": _continue}
```

### 3. Write `project`, if the entries add up to something

`project(led)` receives the `core.Ledger` read for this register and returns `(state, flags)`.
Walk `led.order` (every reader with the same entries gets the same order) and use
`led.valid[i]` for the entry: `.kind`, `.data`, `.principal` (who wrote it), `.at`, `.key`.

```python
def project(led):
    flags = {}
    def flag(i, what):
        if what not in flags.setdefault(i, []):
            flags[i].append(what)
    ...
    for i in led.order:
        e = led.valid[i]
        if e.kind not in KINDS:
            continue          # a kind of another type, or the engine's own
        ...
    return conv, flags
```

What `facilitator.py` does, and why:

- **Rules that need the register go here**, not in a check: a `message` by a principal that is not
  a thread member is flagged `not-a-member` and left out; a `status` by someone other than the
  task's assignee is `not-assignee`; a second `thread` entry is `second-thread`.
- **Flag and ignore; never raise.** The entry is valid and stays in the register; the projection
  decides it does not count. Raising would make a valid entry fail every reader.
- **Check who wrote it.** `e.principal` is the roster's answer, so a kind only the facilitator may
  write is tested with `who != FACILITATOR`. The engine has already proved the signature and the
  key's place on the roster.
- **Order is the register's order.** Do not sort by `at`: the clock is the writer's claim.
- **A terminal state stands**: a later `status` after `completed` is skipped, because every reader
  must reach the same state from the same entries.
- **Return state in plain data** (dicts and lists), so a command can print it or turn it into JSON.

Skip `project` for a type that has no rules beyond its kinds; `log` and a plain list need none.

### 4. Declare the type

```python
TYPES = [RegisterType("conversation", KINDS,
                      description="the facilitator's conversations: group and direct, A2A-shaped",
                      project=project, outside_git=True, feature="facilitator")]
```

- The module-level `TYPES` is a list (or tuple) of `RegisterType`; one module may give several
  (`facilitator.py` gives `conversation` and `audit`). Without it, `load` refuses the module.
- Set `feature` to your Feature's id, so `register-engine types` says who gave the type.
- Set `outside_git=True` when the register must never be committed (messages, audit).
- Fill in `views`, `index` and `render` when your Feature has them; see the table above for what
  calls them today.

### 5. Import only the engine

The module runs inside the engine's process, in an isolated interpreter (`python3 -I`): nothing in
the working folder or `PYTHONPATH` is importable. Import only `re` and the standard library, plus
`registerengine` (`core`, `registertypes`). `facilitator.py` does this on purpose, "so it loads both
into the facilitator's own engine copy and into the register-engine Feature's types folder". A
module that needs another file of your Feature must have it installed where the isolated
interpreter finds it, which is why the self-contained form is the easier one.

### 6. Install it

Your Feature's `install.sh` copies the module to
`/usr/local/lib/register-engine/types.d/<feature>.py`:

- The folder and the file must be owned by root and writable by no one else; so must every folder
  above them up to `/`. `install -m 0644 -o root -g root` does it.
- A module name is a plain `*.py`; `load` reads them in sorted order.
- Two modules giving one type name are both refused, and `register-engine types` says which files.
- Add a check to your Feature's test that `register-engine types` lists the type.

The register-engine Feature itself puts nothing in the folder.

## Try it

Before installing, load the module from a folder you own; the root-owner rule is relaxed to
the running user for a folder given explicitly. The folder and the module must not be writable
by group or others (`chmod 755` and `chmod 644`; a default umask of `002` makes a file group
writable, and `load` refuses it).

```python
from pathlib import Path
from registerengine import registertypes as types

ts = types.load(Path("types.d"))
ts["conversation"].kinds["continue"]({"thread": "t1"})   # raises core.Refused: bad-field
```

Then check a store of real entries:

```sh
register-engine verify <store> --register <name> --type conversation --anchors <anchors>
```

`verify` reads the store as one register and prints how many entries are valid, held and refused,
each refusal with its code, plus the flags your `project` raised. It exits 1 on a refusal, a held
entry or an unruled fork. Unit tests in this Feature (`test/register-engine/unit/test_engine.py`)
do the same with a ledger-like type given through the types folder; copy that pattern.

## Pitfalls

- **A check that needs the register** (does this thread exist) cannot work in a kind check. Use
  `project` and a flag.
- **A change to a kind check is a change to what old entries mean.** Stored entries are checked
  again on every read. A tighter check turns old valid entries into `bad-field` refusals, and the
  entries that descend from them into `refused-parent`. Loosen or add; do not tighten a kind
  that has been written.
- **Never put a secret in `data`.** Entries are stored in the clear and merged to other stores.
- **Do not catch `Refused` in `project`.** `project` runs on valid entries only.
- **`kinds` is frozen** when the type is accepted; changing the dict afterwards changes nothing.
- **An exception when the module loads refuses the whole folder**, naming the file: every type of
  every Feature is unavailable until it is fixed.

## Source

| What | File |
|---|---|
| The type and the loader | `src/register-engine/registerengine/registertypes.py` |
| The refusal a check raises, and the name rule | `src/register-engine/registerengine/core.py` (`Refused`, `REGISTER_RE`, `check_kind`) |
| The index the planned `views` and `index` hooks extend | `src/register-engine/registerengine/adapters.py` (`write_sqlite`) |
| `verify`, which runs `project` | `src/register-engine/registerengine/cli.py` (`cmd_verify`) |
| The worked example | `src/facilitator/types.d/facilitator.py` |
