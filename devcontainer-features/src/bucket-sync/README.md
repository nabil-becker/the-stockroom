
# bucket-sync (push a folder to a bucket, prune what is confirmed) (bucket-sync)

A small command, `bucket-sync push <folder> <remote:path>`, that pushes a folder (a register's store, for example) to an R2 or S3-compatible bucket with rclone, confirms every local file against the remote copy by checksum (size where the remote has no common hash), and only then deletes the local files older than the retention (default 30 days). The bucket is a sync target, never the source of truth: nothing is ever deleted or overwritten on the remote. Idempotent, has a dry run, exits non-zero when any upload fails or is unconfirmed (and then prunes nothing). Credentials come only from rclone's own configuration (RCLONE_CONFIG or RCLONE_CONFIG_<REMOTE>_* in the environment), never from the repository, never logged. Installs rclone (pinned, checksum-verified) when absent, plus the Feature Taskfile.

## Example Usage

```json
"features": {
    "ghcr.io/nabil-becker/devcontainer-features/bucket-sync:1": {}
}
```

## Options

| Options Id | Description | Type | Default Value |
|-----|-----|-----|-----|
| installTaskfile | Also install this Feature's Taskfile into /usr/local/share/go-task/includes.d so its tasks appear under the <id>: namespace of a root Taskfile that includes /usr/local/share/go-task/features.yml (see the go-task Feature). | boolean | true |
| retentionDays | How many days a confirmed local file is kept before bucket-sync prunes it (a whole number; 0 prunes every confirmed file). Override per call with --retention-days, or per container with BUCKET_SYNC_RETENTION_DAYS in containerEnv. | string | 30 |
| rcloneVersion | The rclone release to install when the image has none: an exact version (with or without a leading v) or latest. A version not listed in rclone-checksums.txt is verified against the publisher's SHA256SUMS at build. | string | 1.75.2 |

## How it fits

```text
  a folder (a register's store, a git folder)
     |  bucket-sync push <folder> <remote:path>
     |    1. rclone copy   (never deletes or overwrites remote data)
     |    2. rclone check  (checksum, size where the remote has no hash)
     |    3. delete local files that are confirmed AND older than the retention
     v
  an R2 / S3-compatible bucket (or any rclone remote): a second copy, never the source of truth
  credentials: RCLONE_CONFIG or RCLONE_CONFIG_<REMOTE>_* in the environment (OpenBao, not the repo)
```

| Data | Where it lives | Storage tier |
| --- | --- | --- |
| The pushed folder | wherever the caller keeps it; pruned locally after the remote copy is confirmed | 1 git or 2 shared folder, as the caller chose |
| The remote copy | the bucket | none (outside this collection's tiers: a sync target) |
| Credentials, config, state | none kept by the Feature: rclone reads its own configuration | none |

Tiers are the four of ADR 0045: 1 git, 2 shared folder, 3 personal folder, 4 working set (rebuildable only).

Used in: none yet (built for the spigot's default git-folder store, which otherwise grows without bound)

## What it installs, and what it is

- `/usr/local/bin/bucket-sync`, one bash script, with `bucket-sync push` and `bucket-sync version`.
- `/usr/local/bin/rclone`, when the image has none: the release zip from `downloads.rclone.org`,
  verified against the sha256 pinned in `rclone-checksums.txt` for the version and architecture or,
  for a version not listed there, against the release's `SHA256SUMS`; never piped into a shell. An
  rclone already in the image (the cloud-folder Feature installs the same one) is kept and
  `rcloneVersion` is ignored.
- `/usr/local/share/bucket-sync-feature/options.env`, the baked options.

It is a separate Feature, not a command of cloud-folder: cloud-folder is SharePoint/OneDrive-centric
and about one fixed shared folder in the container, while this is a one-shot push of any folder to
an object bucket. They only share the rclone binary.

## Using it

```sh
bucket-sync push [--dry-run] [--retention-days N | --no-prune] <folder> <remote:path>
```

- `<remote:path>` is any rclone remote path, `r2:my-bucket/spigot` for example. A plain folder works
  too (that is how the tests use a fake remote).
- **Copy.** `rclone copy --immutable`: new files are uploaded, identical ones skipped. A local file
  that differs from a remote file of the same name is a failure, not an overwrite. Nothing is ever
  deleted from the remote, and a remote file the folder does not hold is left alone.
- **Confirm.** `rclone check --one-way` compares every local file with the remote one by checksum
  (S3 and R2 give an MD5 for a single-part upload) and by size where the remote offers no hash
  in common.
- **Prune.** Only after the copy and the check both succeeded for the whole run: a local file is
  deleted when it was confirmed in that check and its modification time is older than the
  retention. Nothing else is touched: a file added meanwhile, an unconfirmed file, a recent file,
  a folder. Empty folders are left in place.
- **Failure.** Any failed upload, differing file or unconfirmed file means exit 1 and no pruning at
  all. A usage error exits 2.
- **Idempotent.** A second run uploads nothing, finds everything confirmed, and prunes nothing new.
- **`--dry-run`** changes nothing, locally or on the remote: it says which old files it would
  prune and which it would have to upload first.
- **Retention** defaults to 30 days (option `retentionDays`; `BUCKET_SYNC_RETENTION_DAYS` in the
  environment; `--retention-days N` per call; 0 prunes every confirmed file; `--no-prune` skips
  pruning).

Output carries counts and relative file names only, never a credential.

## Credentials

Only rclone's own configuration, never the repository and never a command line: `RCLONE_CONFIG`
(a config file in a volume or from OpenBao), or the remote defined in the environment, for a remote
named `r2`:

```sh
RCLONE_CONFIG_R2_TYPE=s3 RCLONE_CONFIG_R2_PROVIDER=Cloudflare \
RCLONE_CONFIG_R2_ACCESS_KEY_ID=... RCLONE_CONFIG_R2_SECRET_ACCESS_KEY=... \
RCLONE_CONFIG_R2_ENDPOINT=https://<account>.r2.cloudflarestorage.com \
  bucket-sync push ./store r2:my-bucket/spigot
```

Fetch the values from OpenBao at the call (the `dcf-secret` helper or `bao`), so they live only in
that process's environment. bucket-sync passes no `-v` flags to rclone and prints none of the
environment.

## Options

| Option | What it does |
| --- | --- |
| `installTaskfile` | Install the Taskfile (default `true`). |
| `retentionDays` | Default retention in days (default `30`). |
| `rcloneVersion` | rclone to install when the image has none (default pinned; `latest` resolves at build). |

## State

None. No login, no volume: rclone reads its configuration from where the caller points it.

## In devcontainer.json

```jsonc
"features": {
    "ghcr.io/nabil-becker/devcontainer-features/bucket-sync:1": {}
}
```

## Checking that it works

```sh
bucket-sync version                       # bucket-sync <version>
bucket-sync push --dry-run ./store r2:my-bucket/spigot
```

The dry run prints how many local files are confirmed and what it would prune, and changes nothing.

## Pairs with

go-task (the Taskfile), cloud-folder (shares the rclone install), openbao (credentials at the
call). It needs no other Feature.

## Tasks

- `bucket-sync:version`: the Feature version and the rclone in use.
- `bucket-sync:push SRC=<folder> DEST=<remote:path> [RETENTION_DAYS=30] [DRY_RUN=true]`: the push
  above; extra flags after `--`.

## Limits and known gaps

- It confirms by checksum only where source and remote share a hash. A remote with none (some
  multipart uploads) is confirmed by size; add `--download` to rclone's check yourself if that is
  not enough (not exposed yet).
- The retention reads the file's modification time, which a copy or a git checkout resets. A
  freshly cloned folder counts as new.
- A file with a newline in its name is never confirmed and so never pruned.
- Empty folders left behind by pruning stay; it never removes a folder.
- Local source only; the bucket is never pulled from.
- A concurrent writer is safe: a file added after the check is not in the confirmed set.

## Why it exists

The spigot's default git-folder store grows without bound; a bucket gives a second copy and room to
prune. cloud-folder (this collection) also uses rclone but is a SharePoint/OneDrive folder
mounted or bisynced into the container; nothing else here pushes a folder to an object store and
prunes after confirming.

## Version and upgrade

The Feature is released with the collection (`task version:change ARTIFACT=devcontainer-features/bucket-sync`).
Pin it by its exact version in `devcontainer.json`. rclone is pinned by `rcloneVersion`; to add a
version to `rclone-checksums.txt`, use the one-liner in the cloud-folder NOTES ("Version and
upgrade"). An upgrade changes only what its CHANGELOG entry says.

## Changes

### [1.0.0] - 2026-12-14

#### Added

- `bucket-sync push <folder> <remote:path>` pushes a folder to an R2 or S3-compatible bucket with
  rclone, confirms every file by checksum (size where the remote has no common hash), then prunes
  the local files older than the retention (default 30 days, option `retentionDays`). It never
  deletes or overwrites remote data, has `--dry-run`, is idempotent, and exits non-zero on any
  failed or unconfirmed upload, pruning nothing. Credentials come only from rclone's configuration.
- The Taskfile `bucket-sync:version` and `bucket-sync:push`.

Action: none.

The full history is in [CHANGELOG.md](https://github.com/nabil-becker/the-stockroom/blob/main/devcontainer-features/src/bucket-sync/CHANGELOG.md).

---

_Note: This file was auto-generated from the [devcontainer-feature.json](https://github.com/nabil-becker/the-stockroom/blob/main/devcontainer-features/src/bucket-sync/devcontainer-feature.json).  Add additional notes to a `NOTES.md`._
