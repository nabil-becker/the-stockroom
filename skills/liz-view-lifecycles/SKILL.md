---
name: liz-view-lifecycles
description: How to present a stack's data and process lifecycles (the default view of standard doc 5). Use with liz-std-lifecycles.
metadata:
  version: "1.0.1"
  tier: experience
  uses: "liz-std-lifecycles archify-artifact"
---

# Data and process lifecycles: the default view

This skill is a **view**: it decides how the document looks. The rules for what it must contain
are in `liz-std-lifecycles`, and they always win. Render everything that skill requires, and never drop a
required element to suit a layout.

Draw every diagram with the `archify-artifact` skill (Mermaid in the document stays valid as the source). This view is replaceable: a stack may swap it for another way of drawing the same content (whiteboard, hand-placed SVG, slide). A replacement must start with its own front matter (`name`, `description`) and must still show every element the std skill requires.

## The default: Markdown in the repository

Markdown: one short Mermaid flowchart per class (left to right through the stages), each with its stage table, then the register.

Keep labels short, put long descriptions in tables rather than diagrams, and read left to right,
then top to bottom.
