---
name: liz-view-c4
description: How to present a stack's C4 models (the default view of standard doc 2). Use with liz-std-c4 when drawing C4 views.
metadata:
  version: "1.0.1"
  tier: experience
  uses: "liz-std-c4 archify-artifact"
---

# C4 models: the default view

This skill is a **view**: it decides how C4 models look. The rules for what they must contain
are in `liz-std-c4`, and they always win. Render everything that skill requires, and never drop
a required element to suit a layout.

Draw every diagram with the `archify-artifact` skill (Mermaid in the document stays valid as the source). This view is replaceable: a stack may swap it for another way of drawing the same content (whiteboard, hand-placed SVG, slide). A replacement must start with its own front matter (`name`, `description`) and must still show every element the std skill requires.

## The default: Markdown in the repository

- One section per level: `## Level 1: system context`, `## Level 2: containers`, then
  `## Level 3: <container>` for each container.
- One Mermaid `C4Context`, `C4Container` or `C4Component` block per view, so the diagram lives
  with the code and is reviewed in the same pull request.
- Under each diagram:
  - a `Sources:` line with the files it rests on;
  - a short table of elements: name, technology, responsibility, current or planned.
- Keep labels short (about 40 characters) and relationship labels to a few words.
- Put long descriptions in the table, not in the diagram.

## Style

- People and external systems are drawn as external. Containers and components keep their
  default colours.
- Read left to right, then top to bottom.
- One diagram per view. Split a crowded view by container rather than shrinking text.
