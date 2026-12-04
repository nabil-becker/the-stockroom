---
name: archify-artifact
description: "Turn an idea or a JSON spec into an interactive archify diagram page that reuses a once-reviewed viewer. With the claude-artifacts tools, publish it as a private Claude artifact; without them (e.g. Copilot CLI), leave it in a local folder. Never self-hosts. Use when asked for an archify diagram as a Claude artifact or a shareable interactive diagram page."
metadata:
  version: "1.0.0"
---

# archify artifact

An archify page is about 940 KB, but about 880 KB of it (viewer script, stylesheet, fonts, licence
notice, translations) is the same in every diagram. This skill splits that viewer out once per
archify version, reviews it once, and gives each diagram a small page (about 60 KB) that loads it.

Never host the result yourself: no GitHub Pages, gists, or own site.

## Which path

- **claude-artifacts tools available** (`guide`, `publish_files`): publish path.
  Read [references/publish-claude.md](references/publish-claude.md) now.
- **Otherwise** (for example Copilot CLI): local path. Read
  [references/local-only.md](references/local-only.md) now. It stops after step 4.

## Steps

1. **Pin archify.** One fixed version, never updated in place:
   [references/pin-and-build.md](references/pin-and-build.md).
2. **Build the diagram** with archify's `finalize` (same file).
3. **Viewer.** Split it and check the split:
   [references/split-and-assemble.md](references/split-and-assemble.md). Then review it or check
   its hashes, as your path file says.
4. **Assemble the page** (same file).
5. **Publish**: publish path only.
6. **Combined page** (optional): publish path only.

## Helper script

`node <this skill>/scripts/archify-artifact.mjs <command>`. Commands: `install`, `paths`,
`build`, `split`, `scan`, `record`, `check`, `assemble`. Each prints JSON; run it with no
command for usage.

## Rules

- Never publish a file that the Claude publishing it has not read in full.
- Never put secrets, personal data or client names into a diagram.
- The pinned archify version and its `REVIEWED.md` live in one folder. A new version means a new
  folder and a new review.
