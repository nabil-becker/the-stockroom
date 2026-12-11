# The board

Built with the `archify-artifact` skill (archify: https://github.com/tt-a1i/archify).

- One folder, one small site. Update the same files; never a new folder per
  request. The operator just refreshes.
- `index.html` has a tab bar across the top, one tab per page, and loads each
  page in an iframe through plain relative links.
- The operator opens it in Edge, not the app's preview pane (the pane can't
  follow relative links). Opening another window is fine.
- Test a render before overwriting a page. If a page didn't render, say so
  plainly.
