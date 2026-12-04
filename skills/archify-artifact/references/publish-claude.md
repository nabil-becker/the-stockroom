# Publish path (claude-artifacts tools available)

The artifact tools require the Claude that publishes a file to have read every byte of it, unless
it wrote the file itself. So the shared parts are read once per archify version and reused, and
each new page needs only its own part read.

## Step 3: shared parts

1. Split and check: [split-and-assemble.md](split-and-assemble.md).
2. `reviewed`: go to step 4.
3. `unreviewed`: run the review now for the new files: [review.md](review.md). Required.
4. `mismatch`: stop. A shared part changed; run a new review (move the old shared folder aside,
   split, review) before going on.

## Step 4: assemble and read

1. `assemble` as in [split-and-assemble.md](split-and-assemble.md), without
   `--allow-unreviewed`.
2. Wrap the page and have it read in full, with the brief in
   [review.md](review.md#reading-a-page). A diagram page is about 100 KB; an explainer with two
   diagrams about 400 KB, most of it its diagram pages and preview styles.

## Step 5: publish

Whoever publishes a file must have read it in full: the reader of that file, or you after reading
it whole yourself.

1. Once per session, call `guide` with topic `pages`, and follow it for exact arguments.
2. **New artifact.** `publish_files` with the page. Then the shared files it loads
   (`sharedFiles` from `assemble`), one of:
   - **copy them** from an artifact that already holds these reviewed files, with `copy_file`,
     so they are not sent again (check names with `list_files` there first); or
   - **publish them**: each reader, after its PASS, adds its own file in patch mode, as below.
   Publish only files whose hashes `check` just confirmed against `REVIEWED.md`.
3. **Updating an artifact.** Call `list_files`, then `publish_files` in patch mode with
   `base_version`. Readers of different files may publish in parallel. On a version conflict,
   read the live version again and retry. Never use replace mode, or remove files, unless the
   owner asks.
4. **Blocked** by a permission or auto-mode check: report the message word for word, say that the
   artifact tools need allowing in Claude Code's settings, and stop. Never retry another way.
5. Artifacts start private to the owner. Never change who can see them.
6. Report:
   - the link;
   - that archify's export and download buttons do not work inside an artifact;
   - a request to reload the artifact and test "Open interactive window" on each diagram.

## Step 6: fallback layout

Use it only when an archify explainer does not fit. Write `index.html` yourself, assemble the
diagram as `diagram.html` (`--name diagram.html`), frame it with `<iframe src="diagram.html">`,
and put a plain link to `diagram.html` under the frame. Framing another file of the same artifact
has been tested and works. When nothing uses `diagram.html` any more, remove it from the
artifact, and say so in the report.
