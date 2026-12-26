# Pin and build

## Pinned version

| | |
|---|---|
| Repository | https://github.com/tt-a1i/archify (Apache-2.0) |
| Version | 3.3.4 |
| Commit | `3dccf81688933b5a019b2487c806ccf2c54e840b` |
| Tag | `v3.3.4`; the commit adds only archify's update manifest, its `archify/` folder is the same |

The stockroom's `.devcontainer/registry.yml` pins the `archify` skill layer to the same commit.
Bumping one means bumping the other (here and in `ARCHIFY` in `scripts/archify-artifact.mjs`) and
running a new review of the shared parts.

## Tools folder

One folder per archify version, outside any repository:

```text
${XDG_DATA_HOME:-~/.local/share}/archify-artifact/3.3.4/
  SOURCE.txt     repository, version, tag, commit, fetch date
  archify/       the pinned checkout; CLI at archify/archify/bin/archify.mjs
  viewer/        the shared parts, the explainer.js patch and REVIEWED.md
```

The home must survive a container restart, or the install and `viewer/REVIEWED.md` are lost and `build`
fails with "archify is not installed". In a Coder workspace only `/workspaces` survives: set
`ARCHIFY_ARTIFACT_HOME` to a folder under it (for example `/workspaces/.state/archify-artifact`) in
`containerEnv`.

`ARCHIFY_ARTIFACT_HOME` replaces the `.../archify-artifact` part. `node scripts/archify-artifact.mjs
paths` prints the folders and whether archify is installed and the shared parts reviewed.

## 1. Pin

```sh
node scripts/archify-artifact.mjs install
```

It fetches the pinned commit (shallow) and writes `SOURCE.txt`. Run again, it only checks the
checkout is still at the pinned commit. It never updates: to change versions, bump the pin as
above. Needs `git` and Node 18 or later.

## 2. Build

1. Write the input in the pinned checkout's own guides (`archify/archify/` there), and keep
   secrets, personal data and client names out:
   - a **diagram**: a JSON spec, following `SKILL.md` and `references/authoring-defaults.md`
     (pick the type with its type router);
   - a **page** (a write-up with its diagrams): a `candidate.archify.md` draft, following also
     `references/explainer-authoring.md`. Prefer this for anything with prose. Its diagrams are
     compact pipe-row blocks (`@architecture`, `@workflow`, `@sequence`, `@diagram <type>
     source=<file>.json` and others); a page holds up to four native diagrams.
   Before building, check:
   - an explainer's `@meta` sets `output` (it is required, and a compare page fails without it);
   - no node sends a message to itself (archify's self-message limit);
   - layout, which costs the most repair rounds against the showcase gate: at most 5 stages, keep
     vertical channels free of labels, use `toSide` top or bottom for fan-in, shorten labels, and try
     it in a scratch folder first. A label field is required, so do not drop labels.
2. Run:

   ```sh
   node scripts/archify-artifact.mjs build <type> <spec.json> <out.html>
   node scripts/archify-artifact.mjs build explainer <candidate.archify.md> <out.html>
   ```

   This runs `node bin/archify.mjs finalize <type|explainer> <input> <out.html> --quality
   showcase --no-update-notice --json` from the pinned checkout, with archify's update check
   switched off (`ARCHIFY_UPDATE_CHECK_DISABLED=1`).
   An explainer draft with no `@meta locale=` is built in English (`@meta locale=en` is added
   to a temporary copy beside it); archify itself falls back to Chinese. `--locale <tag>` picks
   another language.
3. Read the JSON receipt. Fix every gate that fails (`validate`, `deliver`, `check`) using the
   `diagnostics` and their `supportedFixes`, then build again.
4. A browser check that is skipped or not run (no browser here) is fine: say so and carry on.
5. If saving fails on a synced or network drive (atomic-write errors), add `--via-temp`: it
   builds in the system's temporary folder and copies the page and receipts out.

A patch cannot add `@source` entries: a new citation needs a full build.

Keep the built page: it is the input to the split and to assembly. Opened directly, it also
works offline as it is.
