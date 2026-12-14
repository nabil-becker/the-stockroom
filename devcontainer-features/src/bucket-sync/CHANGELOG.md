# Changelog

All notable changes to this Feature, newest first, in the form of
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Each entry says what changed for a user
of the Feature and whether they must act (an option renamed, a task removed, a rebuild needed).
The version in `devcontainer-feature.json` is bumped in the same change that adds its entry
here; `task lint` fails when the entry is missing.

## [1.0.0] - 2026-12-14

### Added

- `bucket-sync push <folder> <remote:path>` pushes a folder to an R2 or S3-compatible bucket with
  rclone, confirms every file by checksum (size where the remote has no common hash), then prunes
  the local files older than the retention (default 30 days, option `retentionDays`). It never
  deletes or overwrites remote data, has `--dry-run`, is idempotent, and exits non-zero on any
  failed or unconfirmed upload, pruning nothing. Credentials come only from rclone's configuration.
- The Taskfile `bucket-sync:version` and `bucket-sync:push`.

Action: none.
