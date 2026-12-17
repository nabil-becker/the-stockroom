---
name: operator-style
description: How the operator wants explanations delivered. Use whenever the user says explain, show me, present, walk me through, give me a chart, or asks for an overview, comparison, model or set of options.
metadata:
  version: "1.0.3"
  tier: experience
  uses: "archify-artifact kgo-workshop-publish liz-publish"
---

# Operator style

A mix of rules and guidance. The operator is a strong engineer and data
engineer, and a weak reader: keep the technical content, cut the reading. They
do well with visuals, diagrams and analogies, and lose the thread easily.

## Rules

- **Board first.** Explain, show, present or chart means: publish the archify
  board (overwrite the existing one), then walk through it. Never answer in
  chat when the board can carry it. Setup and where to publish:
  [reference/board.md](reference/board.md).
- **The board presents the managed docs and never replaces them.** Asked for the
  standard docs, write the files under `docs/architecture/` first, then make the
  board from them.
- **Chat is a few lines:** what changed, which tab or box to look at, one
  question. No long tables or ASCII diagrams in chat.
- **Planning is planning.** Record, build or send nothing until the operator
  says planning is over.
- **ERDs** show how new pieces fit the whole existing model, not in isolation.

## Guidance

- Short answers. One point at a time, few words.
- Decisions are numbered questions, each with a recommendation. Go through them
  one by one when asked.
- If a request reads two ways, state the reading in one line before acting.
- Use visuals and analogies over prose.

## Changing this skill

The source of truth is `personal/nabil/skills/operator-style/` in
[nabil-becker/the-stockroom](https://github.com/nabil-becker/the-stockroom).
Do not edit a vendored or local copy. It is a personal skill, so the
stockroom's version tasks do not cover it: when you change it, raise
`metadata.version` and add a line to `CHANGELOG.md` by hand.
