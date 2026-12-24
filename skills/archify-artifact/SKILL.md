---
name: archify-artifact
description: "Turn an idea or a spec into an interactive archify diagram, or a one-page archify explainer with its diagrams, that reuses shared parts reviewed once per archify version. With the claude-artifacts tools, publish it as a private Claude artifact; without them (e.g. Copilot CLI), leave it in a local folder. Never self-hosts."
metadata:
  version: "1.0.2"
  tier: primitive
---

# archify artifact

An archify page is about 940 KB, but about 880 KB of it is the same in every diagram: the viewer
script, stylesheet, fonts, licence notice and a short theme script. This skill splits those
shared parts out once per archify version, reviews them once, and gives each new page a small
part of its own that loads them. For an explainer it also patches archify's script, so each
diagram's interactive window works inside an artifact.

Never host the result yourself: no GitHub Pages, gists, or own site.

## Which path

- **claude-artifacts tools available** (`guide`, `publish_files`): publish path.
  Read [references/publish-claude.md](references/publish-claude.md) now.
- **Otherwise** (for example Copilot CLI): local path. Read
  [references/local-only.md](references/local-only.md) now. It stops after step 4.

## Steps

1. **Pin archify.** One fixed version, never updated:
   [references/pin-and-build.md](references/pin-and-build.md).
2. **Build** a diagram or an explainer with archify's `finalize` (same file).
3. **Shared parts.** Split them and check the split:
   [references/split-and-assemble.md](references/split-and-assemble.md). Then review them or
   check their hashes, as your path file says.
4. **Assemble the page** (same file).
5. **Publish**: publish path only.
6. **Fallback layout**: publish path only, when an explainer does not fit.

## Helper script

`node <this skill>/scripts/archify-artifact.mjs <command>`. Commands: `install`, `paths`,
`build`, `split`, `wrap`, `scan`, `record`, `check`, `assemble`. Each prints JSON; run it with
no command for usage. `split` applies `scripts/patch-explainer.mjs`. Needs Node 18 or later,
`git`, and `fold`/`cmp` for `wrap`.

## Rules

- Never publish a file that the Claude publishing it has not read in full.
- Never put secrets, personal data or client names into a page.
- The pinned archify version, its `REVIEWED.md` and the explainer.js patch live in one folder.
  A new version means a new folder, a new review and the patch applied again.
