---
name: kgo-workshop-publish
description: Publishes an HTML page, a zip bundle or a folder to the KGO Workshop's web host and hands back a temporary URL that opens after the usual Entra sign-in. Use when the user wants to see or share an HTML page, report, diagram or explainer the agent made, or asks to publish, present or show a page on the Workshop. Posts under the user's own Entra sign-in and says so first.
metadata:
  version: "1.0.1"
  tier: primitive
---

# Publish a page to the KGO Workshop's web host

This is a **copy**. The KGO Workshop's own `kgo-workshop-publish` skill is the source of truth;
this one lives in the-stockroom for sessions that run where the Workshop's copy is not
available (for example our stack in another cluster). Change the Workshop's copy first, then
mirror the change here, in `scripts/publish.py` too.

The web host takes one HTML page, or a bundle of files, and serves it at a temporary URL. This
skill publishes whatever HTML it is given. It does not make the page.

## Tell the user first: the post is made under their sign-in

Before the first post in a session, tell the user this, in these words or words that say all of it:

> I will publish this to the KGO Workshop's web host **under your own Entra sign-in**: the post
> uses the token the Azure CLI (`az`) holds for you, not an identity of my own. This is a recorded
> exception to the rule that an agent never acts under a person's identity. The page will open
> only for people signed in to the tenant.

- Say it once per session, before the first post, never after it. If unsure whether it was said, say it again.
- If the user did not ask for a page to be published, also wait for their go-ahead.
- The script prints a one-line note to its error output at every post. That is not the notice: the user may never see it.

## What it needs

- `az` (Azure CLI), already signed in to the Workshop's tenant by the user.
- `python3` (standard library only).

If `az` is missing or not signed in, the script says so and stops. Tell the user plainly and stop.
Never run `az login` yourself, and never try another way to sign in or get a token.

## Make a page that will show

Pages are served under a Content-Security-Policy.

| Works | Does not work |
|---|---|
| Inline `<script>` and `<style>` | A library, font or image loaded from a CDN or any other host |
| `data:` and `blob:` URLs | `fetch`, XHR or WebSocket calls to anywhere |
| The bundle's own files, by relative path | Frames (`<iframe>`) and forms that post somewhere |

A page that loads a library from a CDN will show broken: inline it, or put it in the bundle and use a relative path.

- One page: a single `.html` file with everything inline.
- A bundle: a folder, or a `.zip` of one, with `index.html` at the root, every other file inside
  by relative path, no symlinks, at most 2000 files, 128 MiB unpacked, 32 MiB as posted.
  Whether the bundle works is yours to check; the server only refuses paths that leave the
  folder, links and oversize posts.

## Publish

```sh
python3 <skill folder>/scripts/publish.py <page.html | bundle.zip | folder>
```

- A folder is zipped in memory. Files and folders whose names start with a dot are left out.
- On success it prints one line of JSON: `{"id": "...", "url": "...", "expires": "..."}`.
- On refusal it prints `Refused: HTTP <status>: <error>` to stderr and exits non-zero. Nothing is retried.

| Exit code | Meaning |
|---|---|
| 0 | Published |
| 1 | The server refused, or could not be reached |
| 2 | The input, `az` or the sign-in is not usable; nothing was posted |

| Refusal | Meaning | What to do |
|---|---|---|
| 401 | Not signed in | Tell the user; the sign-in is theirs |
| 403 | The proxy cannot verify the token | Tell the user; do not retry |
| 404 | The id is unknown or has expired | Post again without `--id` |
| 413 | Too large | Make it smaller |
| 415 | Wrong content type | Give an `.html` file, a `.zip` or a folder |
| 422 | The bundle breaks the rule | Fix the bundle |

Web host: `kgo-workshop-apple-web.eastus2.cloudapp.azure.com`. `KGO_WORKSHOP_WEB_HOST` posts
elsewhere (a host name, with an optional port, not a URL), for example the Workshop's stack in
another cluster. The script looks up the client id of the app `kgo-workshop-web` with `az`;
`KGO_WORKSHOP_WEB_CLIENT_ID` skips the lookup and is the override when that app has another id.

## New version: overwrite, never a second page

Keep the `id` from the first post for the session and post later versions to it:

```sh
python3 <skill folder>/scripts/publish.py <page | zip | folder> --id <id>
```

The page is replaced whole at the same URL and its lifetime restarts. A `404` means it expired:
post without `--id`.

The id is a secret of a sort: whoever holds it can replace the page, and the URL contains it.
Give the URL to the user only. Never put the id or URL in a commit, issue, pull request, log or
message to another agent unless the user asks.

## What to tell the user after a post

- the URL;
- when it expires: 12 hours from its last post, and gone at the Workshop cluster's nightly stop at the latest;
- that it opens only in a browser signed in to the tenant;
- that whoever has the URL can also replace the page.

## Guardrails

- The token never leaves the script. Never run `az account get-access-token`, never print, log or
  store a token, and never post with another tool (`curl`, a browser, an MCP server).
- Publish only what the user would want others in the tenant to see: no credentials, personal
  details or client data.
- One post per version. Do not retry a refusal without changing what caused it.
