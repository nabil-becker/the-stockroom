# Spigot sinks: three reference architectures

Where the entries end up. All three start the same way: the agent drops a `*.json` file into the drop
folder, and one process, `register-engine ingest drop <drop> <store> --register <name> --type spigot
--anchors <file> --key <the route's key> --principal <name>`, checks, signs and stores it in a local
**store** (a folder with one file per entry, each stored once, so copies merge without conflicts). The
sinks differ in where that store is kept and how it travels. The route's key is an agent key on the
register's roster, kept by whoever runs the route, never by the agent writing the entries, and never
in an entry.

Names below (`<repo>`, `<endpoint>`, `<bucket>`) are placeholders: put the real ones in
`.spigot/store.json` only as the user gave them, never a credential.

## 1. Git folder (the default)

```text
agent --> .spigot/drop/*.json --> ingest drop --> docs/spigot/<store>  --commit/push--> git remote
```

- **What**: the store is a folder in a git repository (this one, or a dedicated one). `where` is the
  folder.
- **Run**: `register-engine ingest drop .spigot/drop docs/spigot --register spigot --type spigot
  --anchors docs/spigot.anchors --key <key file> --principal <name>`; then commit and push the folder
  in the same change as the work, or on its own.
- **Why it is the default**: no service to run, history and review come with git, and entries from
  several branches merge as plain new files.
- **Best practice**: the repository's commit check (pre-commit redact check) runs on the store before
  every commit and is never bypassed; the anchors file is committed, the key never is; one pull
  request per change, as the repository's contribution rules say.
- **Don't**: edit or delete a stored entry (it is signed and chained; a prune or ruling is the
  engine's way); keep the key in the repository.

## 2. Web endpoint

```text
agent --> drop --> ingest drop --> local store --> register-engine watch --follow --> relay --POST--> <endpoint>
```

- **What**: the entries are also sent to a web endpoint that collects them (a team's dashboard or
  intake service). `where` is the endpoint's name.
- **Run**: keep the local store as above; a small relay reads `register-engine watch <store> --register
  spigot --type spigot --anchors <file> --follow` (JSON lines, each already checked) and POSTs each
  entry's JSON, with its `id`, over HTTPS. The `id` makes the POST idempotent: the endpoint keeps the
  first and ignores a repeat. The relay remembers its cursor, so a restart resumes.
- **Best practice**: the endpoint's credential lives in the secret store and is injected into the
  relay's environment; it is never in an entry, the drop folder or `.spigot/store.json`. The endpoint
  verifies the entry again with the same type before accepting it.
- **Don't**: post from the agent itself with `curl` (the entry would skip the checks and the
  signature); send the credential in a URL.

## 3. Bucket

```text
agent --> drop --> ingest drop --> local store --copy, never overwrite--> <bucket>/spigot/<entry id>
```

- **What**: the store's files are copied to an object bucket, one object per entry, named by the entry's
  id. `where` is the bucket's name.
- **Run**: after `ingest drop` stores an entry, a copy job uploads only files the bucket does not have
  (for example `rclone copy --ignore-existing <store> <remote>:<bucket>/spigot`). A reader copies the
  other way into its own folder and runs `register-engine verify` on it.
- **Best practice**: the bucket's identity can create objects but not delete or overwrite them
  (versioning on); the credential comes from the secret store at run time; the bucket is private.
- **Don't**: make the bucket public, or give the writer's identity delete rights: a store that a
  writer can rewrite is not a record.

## Choosing

| If | Use |
|---|---|
| One repository, a person reads the history | git folder |
| A team needs one place to see everyone's entries now | web endpoint |
| Entries must outlive any repository, many machines write | bucket |

Start with the git folder; the other two are the same store with a second leg, and moving to one
later changes `.spigot/store.json`, not the entries.
