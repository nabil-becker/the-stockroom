# Local path (no claude-artifacts tools, e.g. Copilot CLI)

The read-every-byte rule belongs to Claude's artifact tools, so a full viewer review is not
required here. This path never publishes and never hosts: no GitHub Pages, gists or any site.

## Step 3: viewer

1. `node scripts/archify-artifact.mjs check <built-page.html>`
   ([split-and-assemble.md](split-and-assemble.md)).
2. `reviewed`: go to step 4.
3. `unreviewed`: run `split <built-page.html>`. Tell the owner the viewer files are unreviewed and
   that the review happens in Claude before publishing. You may offer to run the review now as an
   optional safety check ([viewer-review.md](viewer-review.md)); run it only if they agree.
4. `mismatch`: tell the owner what differs (`problems`). Keep the reviewed folder as it is. To
   continue locally, split into another folder with `--viewer <out-dir>/viewer-unreviewed` and use
   the same `--viewer` when assembling.

## Step 4: assemble, then stop

```sh
node scripts/archify-artifact.mjs assemble <built-page.html> <out-dir> --allow-unreviewed
```

Use an output folder next to the build, for example `.archify/<type>-<slug>-<time>/artifact/`.
`--allow-unreviewed` only lets unreviewed files through when they rejoin exactly to this page; the
JSON says `status: reviewed` or `unreviewed`.

Then report:

- the output folder, the page name, and the review status;
- to open it: the built page opens directly in a browser; the assembled page needs
  `python3 -m http.server 8000 --bind 127.0.0.1 --directory <out-dir>` and
  `http://127.0.0.1:8000/<page>.html` (stop the server afterwards);
- it can be published later from Claude with the claude-artifacts tools: run this skill there on
  the same built page; Claude runs the review if it is missing.
