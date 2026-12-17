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

## Where to publish

Presenting is part of the preference: build the page, publish it, give the
operator the URL, then walk through it. Publish with what the environment has:

| Where | Use |
|---|---|
| KGO / Coder (the Workshop web host is reachable) | `kgo-workshop-publish`. It posts under the operator's own Entra sign-in; say so first. Post later versions with `--id`. |
| The home workshop | `liz-publish`, this stockroom's own skill. |
| Anywhere else | Whatever the harness offers (a preview, a shared folder, an artifact view). If nothing fits, say so and hand over the single self-contained HTML file. |

- Check the host is reachable before promising a URL; if not, say so and use
  the next row.
- Publish hosts serve pages under a Content-Security-Policy that blocks frames,
  so the iframe tab bar above only works opened locally. For a published
  board, use one bundle with `index.html` linking to the other pages.
- Never put the URL or id in a commit, issue or PR.
