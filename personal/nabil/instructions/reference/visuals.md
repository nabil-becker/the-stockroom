# Visuals: reference

The longer version of section 2 of [`personal/nabil/instructions/AGENTS.md`](../AGENTS.md): how to build
and publish a board. It takes over from the `operator-style` skill
([#222](https://github.com/nabil-becker/the-stockroom/issues/222)).

## Build it

- Keep one board per conversation. Update the same page, and never make a new one per request, so the
  operator only has to refresh.
- Build it with the `archify-artifact` skill (archify: <https://github.com/tt-a1i/archify>) unless you
  publish a native artifact.
- Test a render before you overwrite a page. If a page did not render, say so plainly.

## Publish it

- Check that the host is reachable before you promise a URL. If it is not, say so and use the next
  choice in section 2.
- If nothing fits, say so and hand over one self-contained HTML file.
- On the KGO Workshop, post later versions with `--id`, so the URL stays the same. A page expires 12
  hours after its last post, or at the cluster's nightly stop if that comes first.
- Never put a Workshop URL or id in a commit, issue or pull request. Whoever has it can replace the page.

## More than one page

- **Published:** use one bundle, with an `index.html` that links to the other pages. Publish hosts
  block frames.
- **Opened locally:** `index.html` can have a tab bar that loads each page in an iframe through plain
  relative links. Open it in Edge, not the app's preview pane, which cannot follow relative links.
