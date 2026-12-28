
# Headless browser and Mermaid CLI (browser)

Installs Chrome for Testing's chrome-headless-shell (SHA-256 pinned in the Feature) with the system libraries and fonts it needs, and the Mermaid CLI (mmdc) with Puppeteer from a committed npm lockfile on a private, SHA-256-checked Node.js that is not added to PATH. Puts mmdc and chrome-headless-shell on PATH and points PUPPETEER_EXECUTABLE_PATH at the browser; the browser runs sandboxed when the container allows it.

## Example Usage

```json
"features": {
    "ghcr.io/nabil-becker/devcontainer-features/browser:1": {}
}
```

## Options

| Options Id | Description | Type | Default Value |
|-----|-----|-----|-----|
| installTaskfile | Also install this Feature's Taskfile into /usr/local/share/go-task/includes.d so its tasks appear under the <id>: namespace of a root Taskfile that includes /usr/local/share/go-task/features.yml (see the go-task Feature). | boolean | true |
| version | @mermaid-js/mermaid-cli version. The default is the version in the Feature's lockfile, installed with npm ci so every package is checked against its lockfile hash. Any other version (or 'latest') is installed with npm install and is checked only by npm's registry metadata. | string | 12.2.0 |
| nodeVersion | Node.js release used privately by mmdc. Downloaded from nodejs.org and verified against its SHASUMS256.txt. | string | 24.21.0 |

## How it fits

```text
  agent or user --> mmdc (wrapper) --> private Node.js + @mermaid-js/mermaid-cli + puppeteer
                                                |
                                                v
  any puppeteer tool --PUPPETEER_EXECUTABLE_PATH--> chrome-headless-shell (wrapper)
                                                --> Chrome for Testing, sandboxed when it can be
```

| Data | Where it lives | Storage tier |
| --- | --- | --- |
| Nothing | installs programs only; no volume, no hook | none |

Tiers are the four of ADR 0045: 1 git, 2 shared folder, 3 personal folder, 4 working set (rebuildable only).

Used in: none yet

## What it installs

A headless browser and the Mermaid CLI, so an agent can render a Mermaid diagram to PNG or
SVG with no install of its own. Everything lands under `/opt/browser`:

- `node/`: Node.js `nodeVersion` from nodejs.org, checked against its `SHASUMS256.txt`. It is
  private: not on PATH. npm, corepack and the C headers are removed after the install (about
  85 MB).
- `app/`: `@mermaid-js/mermaid-cli` and `puppeteer`, from the Feature's `package.json` and
  `package-lock.json`. With the default `version`, `npm ci` checks every package against
  its lockfile hash. `--ignore-scripts` stops puppeteer from downloading a second browser.
- `chrome-headless-shell/`: Chrome for Testing's `chrome-headless-shell`, at the version the
  locked puppeteer pins (158.0.8127.88). Chrome for Testing publishes no checksums, so the
  SHA-256 of each zip is kept in `chrome-headless-shell.sha256` in the Feature. It was
  checked against the storage bucket's MD5 when it was added. The zip is installed only if
  the hash matches.

On PATH, in `/usr/local/bin`:

- `mmdc`: runs the Mermaid CLI on the private Node.js.
- `chrome-headless-shell`: runs the browser. It adds `--no-sandbox` only when Chrome cannot
  sandbox itself (see Limits).

With `apt-get`, it also installs the libraries Chrome needs (from the browser's `deb.deps`,
less the desktop-only ones), `fonts-liberation` for text, and `curl`, `unzip`, `xz-utils`
and `util-linux` for the install. Names with the `t64` suffix (Debian trixie, Ubuntu noble)
are used when they exist.

Architectures: `x86_64`/`amd64` and `aarch64`/`arm64`. Others fail the build.

Size: about 870 MB under `/opt/browser` (measured on amd64: 464 MB packages, 283 MB browser,
about 125 MB Node.js), plus the apt libraries (estimated at 30 to 60 MB on
`mcr.microsoft.com/devcontainers/base:debian`; not measured).

## Options

- `version` (default `12.2.0`): the `@mermaid-js/mermaid-cli` version. Keep the default: it
  is the locked version, and the only one checked package by package. Any other version, or
  `latest`, is installed with `npm install` next to the locked puppeteer, checked only by npm's
  registry metadata, and the build log says so.
- `nodeVersion` (default `24.21.0`): the private Node.js. The Mermaid CLI needs 22.13 or later.
- `installTaskfile` (default `true`): set it to `false` when you do not use the go-task
  registry.

The browser has no option: it moves with puppeteer, in a release of this Feature.

## State

No state: no volume, no post-create hook. One `containerEnv`:
`PUPPETEER_EXECUTABLE_PATH=/usr/local/bin/chrome-headless-shell`, so any puppeteer project in
the container uses this browser instead of downloading its own. A repo's own `containerEnv`
wins over it.

## Minimal `devcontainer.json`

```json
"features": {
  "ghcr.io/nabil-becker/devcontainer-features/browser:1": {}
}
```

## Verify it works

```bash
mmdc --version                  # 12.2.0
chrome-headless-shell --version # Google Chrome for Testing 158.0.8127.88
task browser:check              # browser: rendered a sample diagram (<n> bytes)
```

The build log ends with the same two versions.

## Composition

- `installsAfter` orders it behind the `go-task` Feature and the official `common-utils`. It
  needs neither: Envbuilder ignores the order, and the install is self-sufficient.
- It installs its own Node.js and puts none on PATH, so it does not clash with the official
  `node` Feature.
- Archify's `browser-check` can use it with `ARCHIFY_CHROME=/usr/local/bin/chrome-headless-shell`.
  That is not set by the Feature, and not tested yet.

## Tasks

With `installTaskfile` on, and a root Taskfile that includes the go-task registry:

- `browser:version`: show the `mmdc` and browser versions.
- `browser:render`: render `INPUT` to `OUTPUT` (default: `INPUT` with `.png`) on white at scale 2;
  extra `mmdc` flags after `--`.
- `browser:check`: render a sample diagram in a throwaway folder; fails when nothing is drawn.

## Limits and troubleshooting

- **Sandbox.** Chrome's sandbox needs user, PID and network namespaces. Docker's default
  seccomp profile, and many Kubernetes runtimes, refuse them to an unprivileged user, and
  Chrome then stops with `No usable sandbox`. The `chrome-headless-shell` wrapper tries the
  namespaces first (`unshare`) and adds `--no-sandbox` only when they are refused, or when it
  runs as root (Chrome refuses root without it). Without the sandbox, a page that exploits
  the browser could reach the container: render only diagrams you trust.
- **Fonts.** Only Liberation (metric-compatible with Arial, Times and Courier). Emoji and CJK
  text draw as boxes. Add `fonts-noto-color-emoji` or `fonts-noto-cjk` in your own image.
- **No checksum from the publisher** for the browser: the pinned SHA-256 is this Feature's.
- `no SHA-256 for ...`: the browser version and `chrome-headless-shell.sha256` disagree; a
  release bug, not something to fix in a consumer.
- No `apt-get`: the build fails and says which tools it needs.
- PNGs hold no HTML labels; SVGs from `mmdc` do, and other tools may not draw them.

## Why this one exists

No published Dev Container Feature for the Mermaid CLI or a pinned headless Chrome is known
to this repository. The usual way is `npm install @mermaid-js/mermaid-cli` per project, which
downloads its own unchecked browser into `~/.cache/puppeteer` on every new container.

## Version and upgrade

The Feature pins all three parts: the Mermaid CLI and puppeteer in `package-lock.json`, the
browser version in `install.sh` with its hashes in `chrome-headless-shell.sha256`, and Node.js
in `nodeVersion`. An upgrade is a Feature release: refresh the lockfile, take the browser
version from puppeteer-core's `revisions.js`, add its hashes, and run the tests. A rebuild
picks it up.

## Changes

### [1.0.0] - 2026-12-26

- New Feature: a headless browser (chrome-headless-shell, SHA-256 pinned) and the Mermaid CLI (mmdc, from a committed npm lockfile) on a private Node.js. Action: none; add the Feature to a devcontainer to adopt it.

The full history is in [CHANGELOG.md](https://github.com/nabil-becker/the-stockroom/blob/main/devcontainer-features/src/browser/CHANGELOG.md).

---

_Note: This file was auto-generated from the [devcontainer-feature.json](https://github.com/nabil-becker/the-stockroom/blob/main/devcontainer-features/src/browser/devcontainer-feature.json).  Add additional notes to a `NOTES.md`._
