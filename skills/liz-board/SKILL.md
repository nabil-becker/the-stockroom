---
name: liz-board
description: Makes a board, a page with diagrams that presents the conversation: picks the visual that fits, builds it phone-readable with archify, publishes it with liz-publish at one id, revises one panel in place, and walks the operator through it. Use when an answer covers structure, flow or a set of decisions, or the operator asks for a board, or sends feedback on a board panel.
metadata:
  version: "1.0.0"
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

Archify explainer is the default page. Inside it, pick the form by the shape of the content:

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

## 2. Build it for a phone

The operator reads boards on a phone, in the Coder web terminal.

- Conclusion first, at most four short reasons under it.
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
