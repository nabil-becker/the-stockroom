# Split the shared parts and assemble the page

Paths are relative to this skill's folder. The shared parts live in `viewer/` in the tools folder
(see [pin-and-build.md](pin-and-build.md)); `--viewer <dir>` uses another folder.

## Split (once per archify version, and for new blocks)

```sh
node scripts/archify-artifact.mjs split <built-page.html>
```

Split an explainer if you can: its diagram pages carry the viewer, so it holds nearly every
shared part.

| Block | Files |
|---|---|
| viewer script (about 488 KB) | `viewer-1.js`, `viewer-2.js`, cut at the end of a top-level self-running block near the middle; each half must compile |
| viewer stylesheet (about 254 KB) | `viewer-1.css` to `viewer-3.css`, cut after a top-level rule |
| each explainer stylesheet | its own file: `explainer-1.css`, `explainer-2.css`, … |
| explainer script (about 62 KB) | `explainer.js`, patched (below) |
| `#archify-software-notices` | `notices.json` |
| inline theme script | `theme.js`: reviewed and hashed, never published; it stays inline |
| a small `<style>` some diagram types add (about 4 KB) | `style-<hash>.css`: reviewed and hashed, never published; it stays inline |
| `#archify-fonts` (about 96 KB) | none: dropped, JetBrains Mono comes from Google Fonts |

Not shared, so read with each page: the translations (`#archify-i18n-data`; they differ by
diagram type) and an explainer's preview styles (`.preview-<diagram id>`, scoped to one diagram).

`split` unzips each diagram page of an explainer and checks it against the hash archify
recorded. It reads the files back and confirms they rejoin byte for byte to the original blocks'
SHA-256. Blocks already in `REVIEWED.md` are kept; `toReview` lists the new files. A reviewed
block that differs stops the split: that is not the reviewed build. A new block that only some
diagram types bring is split, reviewed once and added.

It also refuses viewer files that contain `</script` or `</style`, which could not go inline.

Why two scripts work: the viewer runs as soon as it loads, and its top level is plain `var` and
self-running blocks. Its one top-level `const` comes late and is used only after it is declared.

### The explainer.js patch

The interactive window is a sandboxed `srcdoc` frame. It cannot load the artifact's files, so a
diagram that links the viewer opens unstyled and dead. `split` runs
`scripts/patch-explainer.mjs`, which changes archify's `nativeHtml` in two marked places:

1. an `inlineViewer(html)` helper fetches the viewer files by relative name, once each, and
   replaces each `<link>` and `<script src>` with the file inline (a replacement function, so `$`
   in the code stays literal);
2. archify's gzip branch is removed; a diagram without plain `html` is refused.

The script is idempotent and refuses a script without the expected anchor. `split` runs
`node --check` on the result and writes the patch to `viewer/explainer-js.patch`; `record` adds
both to `REVIEWED.md`. On its own:
`node scripts/patch-explainer.mjs <in.js> <out.js> [--viewer-files viewer-1.css,...]`.

## Check

```sh
node scripts/archify-artifact.mjs check <built-page.html>
```

- `reviewed`: every block the page reuses matches `REVIEWED.md`, and so does every file on disk.
- `unreviewed`: no `REVIEWED.md`, or it lacks a block this page needs (`missing`).
- `mismatch`: something differs (`problems`). Do not reuse the files: run a new review.

`inline` lists the hashes of the theme script and small styles, for the page reader's brief.

## Assemble (every page)

```sh
node scripts/archify-artifact.mjs assemble <built-page.html> <out-dir> [--name page.html]
```

It checks first (`reviewed` needed; the local path may add `--allow-unreviewed`), then writes the
page to `<out-dir>` with the shared files it loads (`sharedFiles`).

A **diagram page**:

- the empty `<style id="archify-fonts">` stays; Google Fonts links load JetBrains Mono;
- `<link>` tags for the viewer CSS, and `<script src>` for `viewer-1.js` then `viewer-2.js`;
- the theme script, small styles and both JSON blocks stay inline;
- archify's feedback footer (it carries the archify author's email) becomes a one-line
  Apache-2.0 credit.

An **explainer**:

- `<link>` tags for its stylesheets and `<script src="explainer.js">` (the patched one); small and
  preview styles stay inline;
- the notices block goes; the credit links `notices.json`;
- each gzipped diagram page in `archify-explainer-prepared` becomes the plain diagram page
  (`html`, no `htmlGzip`), stripped as above, with `</` written `<\/` in the JSON;
- the star prompt and the feedback menu (with the archify author's email) are removed.

It then confirms the relink: the new prepared JSON equals the original with only `htmlGzip`
swapped for `html`, in place, and each diagram page links exactly the viewer files the patch
puts inline. It refuses to write a page with any email address or `mailto:` left.

To view it locally, browsers need a local web server:
`python3 -m http.server 8000 --bind 127.0.0.1 --directory <out-dir>`, then open
`http://127.0.0.1:8000/<page>.html`; stop the server afterwards. The built page opens directly.
