---
name: liz-board
description: "Makes a board, a page with diagrams that presents the conversation: picks the visual that fits, builds it phone-readable with archify, publishes it with liz-publish at one id, revises one panel in place, and walks the operator through it. Use when an answer covers structure, flow or a set of decisions, or the operator asks for a board, or sends feedback on a board panel."
metadata:
  version: "1.0.1"
  tier: experience
  uses: "archify-artifact liz-publish liz-view-c4 liz-view-data-flows liz-view-data-model liz-view-lifecycles liz-view-network liz-view-state liz-view-workflows"
---

# Board

A **board** is a working view of the conversation: one page with diagrams. Anything meant to last
goes in the repo's committed docs first; the board only presents it.

This skill is a view. It does not replace the `liz-view-*` skills: when a board shows a standard
doc (C4, data flows, data model, lifecycles, network, state, workflows), follow that doc's view
skill for the content, and this skill for building and publishing.

## 1. Pick the visual

An archify explainer is always the page: panels that split the content into summaries, decisions
and views. Every view sits in a panel, whatever drew it.

**First, decide whether the diagram needs distinct shapes**: decision diamonds, BPMN events,
IDEF0 arrow sides, chart axes. Decide it yourself from the content; never ask the operator. When
unsure, the answer is no.

- **No:** draw it natively in archify, with the table below.
- **Yes:** draw it with Mermaid (section 1a).
- **Yes, and Mermaid cannot draw it:** a light hand-made SVG for this board only. Do not turn it
  into a standard chart type or a reusable script.

A view that archify can draw always goes in natively, never as a screenshot.

Pick the archify form by the shape of the content:

| Content | Visual | Archify form |
|---|---|---|
| Parts of a system | C4, the lowest useful level; Level 3 when unsure | Full `architecture` JSON in `@diagram architecture source=<file>.json`, `layout.mode: auto`, a `boundaries` box around the container, the C4 kind in each `sublabel` |
| Messages between parties, in order | Sequence | `@sequence` |
| A process with steps and branches | Workflow (BPMN-like) | `@workflow` with `lane` rows for phases |
| Entities and how they relate | ERD of the **whole** model, new parts marked | `@erd` |
| Amounts, shares, before/after | Chart (pie, bar) | ` ```mermaid ` chart, or `@chart` from a CSV |
| Options to choose between | Comparison table | Markdown table with `{good:…}` `{caution:…}` `{bad:…}` |
| Options that change a system's structure | Option diff, one per option (section 2a) | `archify compare architecture` |
| Events over time | Timeline | `@timeline` |
| Numbered decisions | One panel per decision, tag and recommendation in the title | table or `@facts` |

Syntax for each form: `references/explainer-authoring.md` in the archify checkout.

A happy path with failure branches is a `dataflow` (at most five stages), with failures as
`security` edges.

## 1a. Mermaid views

**Requirement:** the Mermaid CLI and a headless browser. They come from the stockroom's `browser`
devcontainer Feature (`ghcr.io/nabil-becker/devcontainer-features/browser`), which puts `mmdc` on
PATH. Fallback, when `mmdc` is missing: `npm install @mermaid-js/mermaid-cli` in a scratch folder
(about 750 MB with its browser) and run it as `npx -s mmdc`. Without either, say so and use archify.

1. Write `<view>.mmd`. Render a PNG: `mmdc -i <view>.mmd -o <view>.png -b white -s 2`.
   Use the PNG: the SVG holds HTML labels that other tools cannot draw.
2. Put it in a panel: `@image id=… path=<view>.png alt="…" caption="…"`.
3. Under it, add `[Open full size](https://<publish host>/a/<id>/<view>.png)` and publish the page
   as a bundle folder (`index.html` plus the PNG). Archify takes only absolute links, so the first
   post gives the page id; build again with that id in the links and post again. An expired page gets
   a new id when posted again, so the links must be rewritten then.

The publish host blocks frames and scripts from other hosts, so Mermaid cannot run live in the page.

## 2. Build it for a phone

The operator reads boards on a phone, in the Coder web terminal.

- Conclusion first, at most four short reasons under it.
- Every proposal shows an example: the option applied to a real case.
- Two to five panels. Each panel title is a question.
- Tables of two or three columns. Node labels of four words or fewer.
- Short sentences, plain words.

Write the draft in a scratch folder under `/tmp`, **never** in the session `files/` folder: forks
copy that folder, and large scratch has filled the home volume.

Full build (the skill path must go through `readlink -f`; archify fails through the symlink):

```sh
SK=$(readlink -f <archify-artifact skill folder>)
node $SK/scripts/archify-artifact.mjs build explainer board.md board.html
```

`node $SK/scripts/archify-artifact.mjs paths` prints the archify checkout (`checkout`) and CLI.
A failed build names the line and a repair; fix the draft and build again.

### Known archify limits

- Compact `@workflow` and `@architecture` draw no boundaries. Use `lane` rows, or the full
  `architecture` JSON, which has `boundaries`.
- A sequence message cannot go from a participant to itself.
- Ids share one namespace across panels, blocks, diagrams and steps. Name a diagram after its
  content (`turn-flow`), not its panel (`turn`).
- At most four native diagrams per page.

## 2a. Option diff

Use it when the operator chooses between options that change a system's structure.

1. Write `current.json`: today's **deployed** setup, checked against what runs, not another option.
   Write one `<option>.json` per option. Use archify's full `architecture` JSON.
2. Add **landmarks** so the reader sees where the piece sits: a title breadcrumb (story › issue),
   the outside system every call ends at, and a `boundaries` box around the piece being changed.
3. Give both files the same fixed grid, so unchanged boxes do not move between tabs.
4. Build one page per option, from the archify checkout's inner `archify` folder:

   ```sh
   ARCHIFY_UPDATE_CHECK_DISABLED=1 node bin/archify.mjs compare architecture current.json option-a.json option-a.html --json --quality showcase
   ```

   The page has three tabs and a Review (▶) that steps through each change.
5. Archify hard-codes the tab names "Before" and "After". Rename them in the built page to
   "Current" and "Option a", then run `archify check option-a.html`.
6. Publish each page with its own id. In chat, walk the changes in the order of the Review steps,
   numbered, and say where each one is on the diagram.

### Check it, lightly

- Trust the build's pass or fail. Do not read the built HTML back.
- View every picture you made before you publish it.
- Take a browser screenshot only when a page looks broken to you or the operator.

## 3. Publish

Use `liz-publish`: the `workshop-secrets` MCP tool `run_with_secret`, env
`{"PUBLISH_TOKEN": "agent/publish#token"}`, command `python3 <liz-publish folder>/scripts/publish.py board.html`.

- **One page id per board.** The first post returns the id; post every later version with
  `--id <id>`. Keep the id in a scratch file for the session.
- A new topic gets a new board, with its own id.
- A **focus board** shows only the current decision. It keeps its id and is republished as the
  talk moves on.
- Never put the id or URL in a commit, issue, PR or message to another agent.
- If the MCP is not loaded, say so and give the operator the built file. Never post another way.

## 4. Revise one panel

The operator's feedback names the panel, for example:
`Where: Panel 3 (ID: fit) … Revise only this panel with Archify panel replacement (patch explainer), keeping its ID.`

1. Write `<id>.md` holding one `##` panel with the **same** `{#id}`.
2. From the archify checkout's inner `archify` folder (`<checkout>/archify`):

   ```sh
   ARCHIFY_UPDATE_CHECK_DISABLED=1 node bin/archify.mjs patch explainer <board.html> <panel-id> <id.md> <board-new.html> --json --quality showcase
   ```

3. Publish `board-new.html` with the same `--id`.

Every other panel stays byte for byte the same. Change the conclusion, shared sources or the panel
order with a full build instead.

## 5. Walk the operator through it

After every publish, in chat:

- the URL (to the operator only) and that it expires 12 hours after the last post;
- what changed, by panel title;
- where to look first.

## Measure

Board revisions per topic; times the operator asked what a panel meant.
