# Review and reading

Readers are subagents on the cheapest model available, one per file:

- Claude Code: the Task tool with `model: haiku`.
- Copilot CLI: the `task` tool with a small model such as `claude-haiku-4.5`.

archify's lines are very long, so every reader reads a wrapped copy:

```sh
node scripts/archify-artifact.mjs wrap <file>... --out <dir>/reading
```

It writes `reading/<file>.txt` with `fold -w 1000` and confirms it with
`fold -w 1000 <file> | cmp - reading/<file>.txt`. It prints that command and the line count.

## One-time review of the shared parts

Once per archify version, after [the split](split-and-assemble.md): every file in `toReview`.

1. **Pre-scan** (optional, cheap): `node scripts/archify-artifact.mjs scan`. A grep with file and
   line that points readers at lines; not the review. Expected in archify 3.3.4: the SVG
   namespace `http://www.w3.org/2000/svg`; `location.assign` to relative drill-down pages; URLs
   in the licence text; in `explainer.js`, sandboxed `srcdoc` frames filled with the page's own
   diagram, and a gzip path (`atob`, `DecompressionStream`) used only for `htmlGzip`, which
   assembled pages no longer carry.
2. **Wrap** every file to review, then start one reader per file, in parallel, with this prompt
   (fill in the paths and line count):

   > Review `<file>` for safety before it is published as part of a web page. First run
   > `fold -w 1000 <file> | cmp - <reading copy>`; if it fails, stop and report that. Then read
   > `<reading copy>` (`<lines>` lines) in consecutive chunks to the last line, skipping nothing,
   > and say how many lines you read. Report FAIL with line and code if you find any of:
   > - network calls: `fetch`, `XMLHttpRequest`, `WebSocket`, `sendBeacon`, `EventSource`;
   > - dynamic code: `eval`, `new Function`, `setTimeout`/`setInterval` with a string, `import()`;
   > - `document.write`, injected scripts, or iframes with a remote `src`;
   > - cookies, or navigation to an outside site (relative pages are fine);
   > - encoded code that is decoded and run;
   > - in CSS: `@import`, or `url()` pointing at a remote host (`data:` is fine).
   >
   > Already cleared, not findings if they match: <the expected items from step 1 for this
   > file>. Otherwise report PASS. Change nothing.

   A reader that did not reach the last line has not reviewed the file: start it again.
3. **Record**, only when every file passed:

   ```sh
   node scripts/archify-artifact.mjs record <built-page.html> --reviewed-by "<model>, one reader per file"
   ```

   It adds the files to `REVIEWED.md` in the shared folder: archify version and commit, the
   review line, and the SHA-256 of every file, of every original block and of the theme script.

Any FAIL: stop, record nothing, and report the findings. Do not publish this archify version.

## Reading a page

Every assembled page is read in full before it is published, from its wrapped copy, with the
same prompt and one change to the cleared list. Brief the reader with what is already cleared,
so it does not stop on it:

- the inline theme script, SHA-256 `<check: theme>`, reviewed as `theme.js`;
- `<link>` and `<script src>` loads of the reviewed files `<assemble: sharedFiles>`;
- Google Fonts links (`fonts.googleapis.com`, `fonts.gstatic.com`) for JetBrains Mono;
- for a diagram page with the loader: its `fetch` of `notices.json` and `i18n.json` only;
- for an explainer: the diagram pages inside `archify-explainer-prepared`, escaped as JSON
  (`\u003c` for `<`), each loading the same reviewed files.

A reader that stops on something already cleared may not be able to be told to continue. Then
start a fresh reader with a corrected brief.
