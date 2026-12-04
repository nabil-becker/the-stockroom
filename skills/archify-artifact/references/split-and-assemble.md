# Split the shared parts and assemble the page

Paths are relative to this skill's folder. The shared parts live in `viewer/` in the tools folder
(see [pin-and-build.md](pin-and-build.md)); `--viewer <dir>` uses another folder.

## Split (once per archify version)

```sh
node scripts/archify-artifact.mjs split <built-page.html>
```

Split an explainer if you can: it holds every shared part, since its diagram pages carry the
viewer. A diagram page gives only the viewer parts; an explainer later adds its own two.

| Block | Files |
|---|---|
| viewer script (about 488 KB) | `viewer-1.js`, `viewer-2.js`, cut at the end of a top-level self-running block near the middle; each half must compile |
| viewer stylesheet (about 254 KB) | `viewer-1.css` to `viewer-3.css`, cut after a top-level rule |
| explainer stylesheet (about 59 KB) | `explainer-1.css`, `explainer-2.css` |
| explainer script (about 62 KB) | `explainer.js` |
| `#archify-software-notices`, `#archify-i18n-data` | `notices.json`, `i18n.json` |
| inline theme script | `theme.js`: reviewed and hashed, never published; it stays inline |
| `#archify-fonts` (about 96 KB) | none: dropped, JetBrains Mono comes from Google Fonts |

An explainer stores each diagram page gzipped in its `archify-explainer-prepared` JSON. `split`
unzips it and checks it against the hash archify recorded.

It reads the files back and confirms they rejoin byte for byte to the original blocks' SHA-256.
Files already in `REVIEWED.md` are kept, not rewritten; `toReview` lists the new ones. A reviewed
block that differs stops the split: that is not the reviewed build.

Why two scripts work: the viewer runs as soon as it loads, and its top level is plain `var` and
self-running blocks. Its one top-level `const` comes late and is used only after it is declared.

## Check

```sh
node scripts/archify-artifact.mjs check <built-page.html> [--inline-json]
```

- `reviewed`: every block the page reuses, and the theme script, matches `REVIEWED.md`, and so
  does every file on disk.
- `unreviewed`: no `REVIEWED.md`, or it lacks a block this page needs (`missing`).
- `mismatch`: something differs (`problems`). Do not reuse the files.

`theme` gives the theme script's hash, for the page reader's brief.

## Assemble (every page)

```sh
node scripts/archify-artifact.mjs assemble <built-page.html> <out-dir> [--name page.html] [--inline-json]
```

It checks first (`reviewed` needed; the local path may add `--allow-unreviewed`), then writes the
page to `<out-dir>` with the shared files it loads.

A **diagram page**:

- the empty `<style id="archify-fonts">` stays; Google Fonts links load JetBrains Mono;
- `<link>` tags for the CSS files replace the stylesheet;
- by default a small loader replaces the viewer script: it fetches `notices.json` and
  `i18n.json`, adds them with their original ids, then loads `viewer-1.js` and, once that has
  loaded, `viewer-2.js`. With `--inline-json` the JSON blocks stay and two `<script src>` tags
  load the viewer. Use it for a diagram in another language: `i18n.json` follows the language
  it was split from;
- archify's feedback footer (it carries the archify author's email address) becomes a one-line
  Apache-2.0 credit.

An **explainer** (JSON always inline):

- `<link>` tags for `explainer-1.css` and `explainer-2.css`, and `<script src="explainer.js">`;
- each gzipped diagram page in `archify-explainer-prepared` becomes the plain diagram page,
  stripped as above with `--inline-json`. It opens in a sandboxed frame without an origin, where
  `<link>` and `<script src>` work but a `fetch` of the JSON files would not;
- the star prompt and the feedback menu (with the archify author's email) are removed, and a
  one-line Apache-2.0 credit is added.

It then confirms the relink: the new prepared JSON equals the original with only `htmlGzip`
swapped for `html`, in place, and each diagram page loads `viewer-1.js` then `viewer-2.js`. It
refuses to write a page that still has an email address.

The page keeps everything else, inline: the diagrams, page shell, theme script and any
page-specific `<style>`. The JSON stays escaped (`\u003c` for `<`).

To view it locally, browsers need a local web server:
`python3 -m http.server 8000 --bind 127.0.0.1 --directory <out-dir>`, then open
`http://127.0.0.1:8000/<page>.html`; stop the server afterwards. The built page opens directly.
