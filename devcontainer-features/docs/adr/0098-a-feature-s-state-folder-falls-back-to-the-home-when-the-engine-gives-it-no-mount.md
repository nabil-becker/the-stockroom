# ADR-0098: A Feature's state folder falls back to the home when the engine gives it no mount

| | |
|---|---|
| **Status** | accepted |
| **Date** | 2026-12-04 |
| **Deciders** | the Operator |

## Context

Each state-owning Feature keeps its tool's login and settings in
`/var/lib/devcontainer-features/<id>`, backed by a named volume from the Feature's `mounts`
(ADR-0045). Envbuilder, which builds Coder workspaces, ignores `mounts` (in `devcontainer.json`
and in a Feature) and does not run a Feature's lifecycle hooks, only the repo's own (see
ADR-0095). Every Coder start is a fresh container from the image, so those folders are folders of
the image or missing (and `/var/lib/devcontainer-features` is root's), and every login (gh, git,
Claude Code, OpenBao, ...) is lost at each restart. The home folder there is a volume (a PVC) that
survives.

The stockroom workstation works around it with its own `postStartCommand` script that links a
fixed list of these folders into `~/.local/state/devcontainer-features/`. The copilot Feature
already does the same for its own folder (`copilot-home`, into `~/.copilot`).

## Decision

`dcf-persist`, the shared helper every Feature's setup script calls (vendored from
`src/common`), gets a home fallback. For a direct child of `/var/lib/devcontainer-features`
(`DCF_STATE_ROOT`) that is missing or a folder of the container filesystem (no volume or bind
mount), it makes the folder a link to
`${XDG_STATE_HOME:-$HOME/.local/state}/devcontainer-features/<name>` (mode 700, the invoking
user's `HOME`), with `sudo -n` when the parent is root's, and reports the backing as `home`.

- Only when that home folder is itself not on the container filesystem; otherwise nothing is
  gained and the folder is left as it is.
- A mount, a link already there (made by `copilot-home`, the stopgap or an earlier run) and any
  folder elsewhere (a repo's own directory variable) are never touched.
- A folder of the image with content is moved (copied, then removed without crossing into a
  mount) into an empty or missing home folder: nothing is lost, and the image copy would be lost
  at the next start anyway. When both have content nothing changes and one line says to merge them
  by hand; there is no rule that knows which copy wins.
- `DCF_PERSIST_FALLBACK=0` turns it off. go-task uses it: its folder holds a Taskfile generated
  into the image on purpose. open-model-agent uses it too: its models are large and re-pullable,
  so they stay ephemeral rather than fill the home volume.
- Never fatal; without root or passwordless sudo the problem is reported and the state stays in
  the image.

No new lifecycle hooks: with the devcontainer CLI, the Feature's mounts apply, and a link made at
post-create stays for the container's life; under Envbuilder no Feature hook runs at all. There,
the repo calls `dcf-persist /var/lib/devcontainer-features/<id>...` from its own
`postStartCommand`, which runs in every new container.

## Options considered

### Option 1: the fallback in dcf-persist (chosen)

One helper, already called by every state-owning Feature and on PATH for repos, so all Features
behave the same and a repo's Envbuilder workaround is one line.

### Option 2: a post-start hook in every Feature

Adds a hook to a dozen Features, and under Envbuilder it still would not run. Lost.

### Option 3: keep the workaround in each consuming repo

Each repo keeps a list of Feature folders and its own linking script, which drifts from the
Features. Lost; the stockroom's own script goes once the Features are released and pinned.

### Option 4: point each tool's directory variable at the home in `containerEnv`

Feature metadata is static and cannot know the remote user's home at build; it would also move the
state off the volume where the engine does mount it. Lost.

## Consequences

- On Coder the state of every Feature lives in the home volume: it survives restarts and rebuilds
  while that volume lives, and takes space in it (open-model-agent opts out, so models do not).
- A new backing, `home`, appears in the setup scripts' first line.
- Every Feature installs its copy as `/usr/local/bin/dcf-persist` and the last one wins, so the
  Features that carry it are released together.
- The stockroom's `.devcontainer/feature-state.sh` is removed after these releases are pinned in
  the workstation, replaced by one `dcf-persist` line in its `postStartCommand`.

## Change log

| Date | Change |
|---|---|
| 2026-12-04 | First draft. |
