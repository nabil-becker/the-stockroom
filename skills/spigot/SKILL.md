---
name: spigot
description: "Write one spigot entry at the end of each unit of work (what was asked, what came out, the evidence, the friction, the resources) as a JSON file into the drop folder, so the work is recorded in a store the user chose. Asks the user once which store to use (git folder, web endpoint or bucket) and records the answer. Use at the end of every unit of work (a merged PR, a finished sub-issue, a session's task), or when the user says spigot, log this, or record this work. Text and ids only, never secrets or email addresses."
allowed-tools: Read, Glob, Bash
metadata:
  version: "1.0.1"
  tier: primitive
---

# Spigot

A spigot entry is the short record an agent leaves when a unit of work ends. It is a signed,
mergeable register entry of type `spigot` (the `spigot` Feature of the stockroom, on
register-engine's `log`). You do not sign anything and you do not run the engine: you write one
small JSON file into a folder, and `register-engine ingest drop` checks it, signs it with its own
key, records the route and stores it.

## When

At the **end of each unit of work**: one unit (a sub-issue, a PR, a task the user gave you) is one
entry, written after the work is merged or handed back, never in the middle. Several units in a
session are several entries. No work done (a question answered) is no entry. Write it even when the
work failed: say so in `out` and `friction`.

## 1. The store: ask once, then remember

Read `.spigot/store.json` at the repository root (create `.spigot/` if absent).

- **It exists**: use it, and do not ask again. Ask again only when the user says to change the store.
- **It does not exist**: ask the user **once**, in one short question with a recommendation:

  > Where should spigot entries be stored? 1. a git folder in this repository (recommended), 2. a web
  > endpoint, 3. a bucket.

  Then write what they chose (no credentials, ever: a secret is named by where it is kept, not
  given):

  ```json
  {"sink": "git-folder", "where": "docs/spigot", "drop": ".spigot/drop"}
  ```

  `sink` is `git-folder`, `web-endpoint` or `bucket`. `where` is the folder, the endpoint's name or the
  bucket's name as the user gave it. `drop` is the drop folder you write to (default `.spigot/drop`).
  If the user gives no answer, use the default (`git-folder`, `docs/spigot`) and say you did.

`references/sinks.md` has a short reference architecture for each sink. Offer the one chosen, do not
build it unasked.

## 2. The entry

A file `{"kind": "entry", "data": {...}}`. All five fields are required text; none may be empty.

| Field | Put in it |
|---|---|
| `asked` | What was asked, in the asker's terms: an issue number and its title, or the request in a line |
| `out` | What came out, with ids: the PR and commit, the files, the issues opened |
| `evidence` | How a reader checks it: ids, CI run result, the command that was run and its result |
| `friction` | What got in the way (a rule, a missing tool, a retry, a wrong assumption), or `none` |
| `resources` | What it cost in dollars at list price, or `not measured` and why |

At most 8000 characters per field; one or two sentences is usually right. Do not add other fields
(an unknown one is refused). Do not set `route`: the engine records it.

```json
{
  "kind": "entry",
  "data": {
    "asked": "Issue 130: add the spigot entry type",
    "out": "PR 137, squash commit 3e02c28; src/spigot/types.d/spigot.py",
    "evidence": "lint and test-scenarios green on PR 137; test_spigot.py 34 passed",
    "friction": "none",
    "resources": "not measured: no meter in this session"
  }
}
```

## 3. Text and ids only: never secrets

The entry is stored in the clear and merged to other stores. Put in it names, numbers, commit hashes,
paths and URLs of things that are already public to the reader. **Never** put in it a password, token,
key, bearer header, connection string with a password, or an email address, or the contents of a file
that holds one. The type refuses an entry that looks like one (an email address, a private key, a
GitHub, chat or cloud token, a JWT, a bearer token, a password in a URL, or `password`, `secret`,
`token` or `api_key` assigned a value) and the store's own commit check (a git folder's pre-commit
redact check) runs on what is stored. A refusal is a guard working: reword, do not hide the text.
Describe a secret by what it is for ("the publish token") and where it is kept, never by its value.

## 4. Write it into the drop folder

Write under a name that does not end in `.json`, then rename, so the engine never picks up a
half-written file:

```sh
drop=.spigot/drop
mkdir -p "$drop"
f="$drop/$(date -u +%Y%m%dT%H%M%SZ)-<issue-or-task-id>"
cat > "$f.part" <<'JSON'
{"kind": "entry", "data": {"asked": "...", "out": "...", "evidence": "...", "friction": "none", "resources": "not measured: why"}}
JSON
mv "$f.part" "$f.json"
```

Use the `drop` value from `.spigot/store.json`. One file per entry, a new name each time; never edit
or reuse a file already dropped. The file is removed once it is stored.

A file the engine refuses is moved to `rejected/` inside the drop folder with a `<name>.why` file
holding the code and the reason (it names the field, never the text). If that folder has a `.why`
for your file, read it, fix the entry and drop a new file. If nothing consumes the drop folder, the
file simply waits: say so in your hand-off, do not work around it by signing or storing the entry
yourself.

## What not to do

- Do not ask the user again which store to use once `.spigot/store.json` exists.
- Do not write entries mid-task, or one for every command.
- Do not put secrets, email addresses or whole logs in an entry: ids and a line of text.
- Do not sign, store, edit or delete entries other than your own just-dropped file.
