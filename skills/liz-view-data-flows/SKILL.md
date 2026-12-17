---
name: liz-view-data-flows
description: How to present a stack's data flows (the default view of standard doc 4). Use with liz-std-data-flows.
metadata:
  version: "1.0.1"
  tier: experience
  uses: "liz-std-data-flows archify-artifact"
---

# Data flows: the default view

This skill is a **view**: it decides how the document looks. The rules for what it must contain
are in `liz-std-data-flows`, and they always win. Render everything that skill requires, and never drop a
required element to suit a layout.

Draw every diagram with the `archify-artifact` skill (Mermaid in the document stays valid as the source). This view is replaceable: a stack may swap it for another way of drawing the same content (whiteboard, hand-placed SVG, slide). A replacement must start with its own front matter (`name`, `description`) and must still show every element the std skill requires.

## The default: Markdown in the repository

Markdown: a level 0 and a level 1 diagram (Mermaid, boundaries as subgraphs), each followed by a flow table: from, to, data item, boundary crossed, guard.

Keep labels short, put long descriptions in tables rather than diagrams, and read left to right,
then top to bottom.
