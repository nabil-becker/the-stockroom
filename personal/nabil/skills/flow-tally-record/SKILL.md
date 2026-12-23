---
name: flow-tally-record
description: "The format of the metrics tally: one private local line per answer form and session. Use when writing or reading the tally."
metadata:
  version: "0.1.0"
  tier: primitive
---

# Tally record

File: `$CLAUDE_CONFIG_DIR/metrics/tally.md` (outside Claude Code, any local file that lasts).
It is local and private: **never put it in a public repo**. Count; do not copy what was said.

One line per form an answer took (words, board, diagram, spoken walk-through):

`date | form | times used | misses`

A miss is the operator having to ask what was meant.

Also add the counts each flow skill lists under "Measure".
