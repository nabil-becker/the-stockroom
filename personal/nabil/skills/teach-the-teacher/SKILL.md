---
name: teach-the-teacher
description: "Explains work that another agent or session did, in levels: whoever did it briefs a presenter, and the presenter takes the operator through it on a board, checking before going deeper. Use when the operator asks to be taught, or walked through, work they did not follow."
metadata:
  version: "0.1.0"
  tier: experience
  uses: "liz-board"
---

# Teach the teacher

The agent that did the work knows too much to explain it well in one go. So it teaches a presenter
first, and the presenter teaches the operator. One agent can be both: write the brief anyway.

## 1. Get the brief

Ask whoever did the work for:

- **The parts:** what each one is, in plain words.
- **Normal:** what it looks like when it works.
- **Examples:** real ones, with real values.
- **Certainty:** what was checked, and what is assumed.
- **Words:** each term the operator may not know.

Read it before you say anything. If a part is missing, ask for it. If it cannot be had, say which part
is missing and ask whether to go on.

## 2. Show it in levels

Put the brief on a board with `liz-board`, or the way your instructions make boards. One panel per level:
the whole picture first, then each step down.

Take one level at a time, each with its picture and one example. Say what is assumed. Then stop and offer
the next moves: **Deeper**, **Again**, **Stop**. Use the app's next-step buttons where it has them.

"Again" means another picture or example, not the same words.

Leave secrets, private addresses and other people's personal details off the board.

## Measure

Levels shown; times the operator asked for a level again. Note both with the session's tally, if tracking
is on.
