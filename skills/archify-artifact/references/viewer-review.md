# Viewer review

Once per archify version, after [the split](split-and-assemble.md). Required on the publish path;
optional on the local path.

## 1. Pre-scan (optional, cheap)

```sh
node scripts/archify-artifact.mjs scan
```

A grep for the patterns below, with file and line. It only points reviewers at lines; it is not
the review. Expected in archify 3.3.4: the SVG namespace `http://www.w3.org/2000/svg`,
`location.assign` to relative drill-down pages, and URLs in the licence text.

## 2. One subagent per file

Start one subagent for each viewer file (`viewer-1.js`, `viewer-2.js`, each `viewer-N.css`,
`notices.json`, `i18n.json`), on the cheapest model available, in parallel:

- Claude Code: the Task tool with `model: haiku`.
- Copilot CLI: the `task` tool with a small model such as `claude-haiku-4.5`.

Prompt for each (fill in the path and line count from the `split` output):

> Review `<path>` (`<lines>` lines) for safety before it is published as part of a web page.
> Read every line, in chunks of about 700 lines, until the end; say how many lines you read.
> Report FAIL with file, line and the code if you find any of:
> - network calls: `fetch`, `XMLHttpRequest`, `WebSocket`, `navigator.sendBeacon`, `EventSource`;
> - dynamic code: `eval`, `new Function`, `setTimeout`/`setInterval` with a string, `import()`;
> - `document.write`, injected `<script>` elements, or iframes with a remote `src`;
> - cookies, or navigation to an outside site (relative pages are fine);
> - encoded code that is decoded and run;
> - in CSS: `@import`, or `url()` pointing at a remote host (`data:` is fine).
>
> Otherwise report PASS. Change nothing.

A subagent that did not reach the last line has not reviewed the file: run it again.

## 3. Record

Only when every file passed:

```sh
node scripts/archify-artifact.mjs record <built-page.html> --reviewed-by "<model>, one subagent per file"
```

It writes `REVIEWED.md` in the viewer folder: archify version and commit, date, reviewer, and the
SHA-256 of every file and of every original block. Any FAIL: stop, keep no `REVIEWED.md`, and
report the findings; do not publish this archify version.
