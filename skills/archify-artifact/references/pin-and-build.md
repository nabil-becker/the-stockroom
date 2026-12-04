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
running a new viewer review.

## Tools folder

One folder per archify version, outside any repository:

```text
${XDG_DATA_HOME:-~/.local/share}/archify-artifact/3.3.4/
  SOURCE.txt     repository, version, tag, commit, fetch date
  archify/       the pinned checkout; CLI at archify/archify/bin/archify.mjs
  viewer/        viewer-1.js, viewer-2.js, viewer-N.css, notices.json, i18n.json, REVIEWED.md
```

`ARCHIFY_ARTIFACT_HOME` replaces the `.../archify-artifact` part. `node scripts/archify-artifact.mjs
paths` prints the folders and whether archify is installed and the viewer reviewed.

## 1. Pin

```sh
node scripts/archify-artifact.mjs install
```

It fetches the pinned commit (shallow) and writes `SOURCE.txt`. Run again, it only checks the
checkout is still at the pinned commit. It never updates: to change versions, bump the pin as
above. Needs `git` and Node 18 or later.

## 2. Build

1. Write the JSON spec. Follow archify's own `archify/archify/SKILL.md` and
   `references/authoring-defaults.md` in the checkout (pick the type with its type router).
   Keep secrets, personal data and client names out.
2. Run:

   ```sh
   node scripts/archify-artifact.mjs build <type> <spec.json> <out.html>
   ```

   This runs `node bin/archify.mjs finalize <type> <spec.json> <out.html> --quality showcase
   --no-update-notice --json` from the pinned checkout, with archify's update check switched off
   (`ARCHIFY_UPDATE_CHECK_DISABLED=1`).
3. Read the JSON receipt. Fix every gate that fails (`validate`, `deliver`, `check`) using the
   `diagnostics` and their `supportedFixes`, then build again.
4. `browser-check: skipped` with `viewer/chrome-unavailable` means no browser here. Say so and
   carry on; `ok` stays `false` for that reason only.
5. If writing the output fails on a synced or network drive, add `--via-temp`: it builds in the
   system's temporary folder and copies the page and receipts out.

Keep the built page: it is the input to the split and to assembly. Opened directly, it also
works offline as it is.
