# Split the viewer and assemble the page

Paths are relative to this skill's folder. The viewer folder is `viewer/` in the tools folder
(see [pin-and-build.md](pin-and-build.md)); `--viewer <dir>` uses another.

## Split (once per archify version)

```sh
node scripts/archify-artifact.mjs split <built-page.html>
```

It cuts these blocks out of the built page and writes them to the viewer folder:

| Block | Files |
|---|---|
| viewer script (about 488 KB) | `viewer-1.js`, `viewer-2.js`, cut at the end of a top-level self-running block near the middle; each half must compile on its own |
| stylesheet (about 254 KB) | `viewer-1.css` to `viewer-3.css` (two below 200 KB), cut after a top-level rule |
| `#archify-software-notices` | `notices.json` |
| `#archify-i18n-data` | `i18n.json` |
| `#archify-fonts` (about 96 KB) | none: dropped, JetBrains Mono comes from Google Fonts |

It then reads the files back and confirms they rejoin byte for byte to the original blocks'
SHA-256. A failure stops here. If the folder already holds a `REVIEWED.md`, it writes nothing:
when the page matches it says so, otherwise it stops (move the old review aside first).

Why two scripts work: the viewer runs as soon as it loads, and its top level is plain `var` and
self-running blocks. Its one top-level `const` comes late and is used only after it is declared.

`i18n.json` depends on the diagram's language. The review covers the language it was split from;
a diagram in another language fails the check below and needs its own review.

## Check

```sh
node scripts/archify-artifact.mjs check <built-page.html>
```

- `reviewed`: `REVIEWED.md` matches this archify version, every viewer block of this page, and
  every file on disk.
- `unreviewed`: no `REVIEWED.md` yet.
- `mismatch`: something differs; `problems` lists it. Do not reuse the files.

## Assemble (every diagram)

```sh
node scripts/archify-artifact.mjs assemble <built-page.html> <out-dir> [--name diagram.html]
```

It checks first (`reviewed` needed; the local path may add `--allow-unreviewed`), then writes the
page to `<out-dir>` with the viewer files next to it:

- the empty `<style id="archify-fonts">` stays; Google Fonts links load JetBrains Mono;
- `<link>` tags for the CSS files replace the stylesheet;
- a small loader replaces the viewer script: it fetches `notices.json` and `i18n.json`, adds them
  as `<script type="application/json">` with their original ids, then loads `viewer-1.js` and,
  once that has loaded, `viewer-2.js`;
- archify's feedback footer (it carries the archify author's email address) becomes a one-line
  Apache-2.0 credit; the script refuses to write a page that still has an email address.

The page keeps the diagram SVG, the page shell, the theme script and any diagram-specific
`<style>`. Read the assembled page in full before publishing it.

Viewing it locally needs a local web server, as browsers block `fetch` from `file://`:
`python3 -m http.server 8000 --bind 127.0.0.1 --directory <out-dir>`, then open
`http://127.0.0.1:8000/<page>.html`; stop the server afterwards. The built page opens directly.
