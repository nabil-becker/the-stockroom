# Changelog

All notable changes to this Feature, newest first, in the form of
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Each entry says what changed for a user
of the Feature and whether they must act (an option renamed, a task removed, a rebuild needed).
The version in `devcontainer-feature.json` is bumped in the same change that adds its entry
here; `task lint` fails when the entry is missing.

Entries from 1.0.0 to 1.0.2 were generated from the commit history (`.github/scripts/changelog.py backfill`) and the "Changes in x.y.z" sections that NOTES.md used to hold; most list commit subjects as written then; the newest of them is in wording for users.

## [1.1.0] - 2026-12-04

### Added

- `dcf-persist` home fallback (ADR-0098): a Feature's state folder under
  `/var/lib/devcontainer-features` that no mount backs (Envbuilder, so Coder, ignores Feature
  `mounts`) becomes a link to `${XDG_STATE_HOME:-~/.local/state}/devcontainer-features/<name>`
  (mode 700, made with `sudo -n` when needed), reported as a new backing, `home`. Only when the
  home folder is on a volume; a mount, an existing link and any other path are never touched. A
  folder of the image with content is moved into an empty home folder; when both have content
  nothing changes and it is reported. `DCF_PERSIST_FALLBACK=0` turns it off. Never fatal.

Action: none with the devcontainer CLI (the mounts apply). Under Envbuilder, which runs no
Feature hook, call `dcf-persist /var/lib/devcontainer-features/<id>...` from the repo's
`postStartCommand` (see the notes). Every Feature installs its copy as `/usr/local/bin/dcf-persist`
and the last one wins, so bump them together.

## [1.0.5] - 2026-11-24

### Added

- `dcf-skills.sh` (backlog `skills-shared-helper`): the component registry's skills hand-over that
  `agent-adapter-claude` and `agent-adapter-copilot` both carried, now one file; each adapter
  carries it verbatim inside its script, between marker lines, and `task common:check` fails on a
  stale copy (`task common:sync` refreshes it). Nothing is installed by this Feature for it; no
  change in behaviour.

## [1.0.4] - 2026-11-03

### Changed

- The README now has a "How it fits" section with a small diagram of how the Feature sits in a devcontainer, a table of the data it keeps and the storage tier of each, and "Used in" links to the reference architectures that use it. Documentation only: the Feature itself is unchanged. Nothing to do.

## [1.0.3] - 2026-11-03

### Added

- This changelog: every release of this Feature now has an entry here, written for its users, and the Feature's README shows the latest three under "Changes". Nothing to do.

## [1.0.2] - 2026-10-28

### Fixed

- Build-time downloads retry on transient network errors, so a flaky connection no longer fails the container build outright. Rebuild the container to pick it up. No change to options or tasks; nothing to do. ([#94](https://github.com/nabil-becker/devcontainer-features/pull/94))

## [1.0.1] - 2026-10-21

### Fixed

- Az installs the Azure CLI; Feature tasks run in the caller's folder ([#48](https://github.com/nabil-becker/devcontainer-features/pull/48))

## [1.0.0] - 2026-10-15

### Changed

- Features/true up features ([#11](https://github.com/nabil-becker/devcontainer-features/pull/11))
