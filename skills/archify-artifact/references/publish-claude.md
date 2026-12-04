# Publish path (claude-artifacts tools available)

The artifact tools require the Claude that publishes a file to have read every byte of it, unless
it wrote the file itself. So the viewer is read once per archify version and reused.

## Step 3: viewer

1. Split and check: [split-and-assemble.md](split-and-assemble.md).
2. `reviewed`: go to step 4.
3. `unreviewed`: run the full review now: [viewer-review.md](viewer-review.md). Required.
4. `mismatch`: stop. Something in the viewer changed; run a new review (move the old viewer folder
   aside, split, review) before going on.

## Step 4: assemble

`assemble` as in [split-and-assemble.md](split-and-assemble.md), without `--allow-unreviewed`.
Then read the assembled page in full yourself (it is about 60 KB).

## Step 5: publish

1. Once per session, call `guide` with topic `pages`, and follow it for exact arguments.
2. **New artifact.** `publish_files` with the page. Then the viewer files, one of:
   - **copy them** from an artifact that already holds this reviewed viewer, with `copy_file`,
     so they are not sent again (check names with `list_files` there first); or
   - **publish them**: whoever publishes a file must have read it in full. Let each review
     subagent, after its PASS, add its own file in patch mode (it has just read it); or read
     each file in full yourself, in chunks of about 700 lines, and publish them.
   Publish only files whose hashes `check` just confirmed against `REVIEWED.md`.
3. **Updating an artifact.** Call `list_files`, then `publish_files` in patch mode with
   `base_version`. On a version conflict, read the live version again and retry. Never use
   replace mode unless the owner asks.
4. Artifacts start private to the owner. Never change sharing.
5. Report the link, and say that archify's export and download buttons do not work inside an
   artifact.

## Step 6: combined page (optional)

A write-up as `index.html`, with the diagram assembled as `diagram.html` (`--name diagram.html`),
shown in an `<iframe src="diagram.html">` with a plain link to `diagram.html` under it.

Not yet confirmed: that one page of an artifact can frame another file of the same artifact. The
first time, publish the combined page and check in a browser that the frame shows the
interactive diagram. Until that check has passed once, tell the owner it is unconfirmed; if it
fails, publish the standalone page (confirmed working) and link it from the write-up instead.
Write the write-up yourself; it is then read in full by definition.
