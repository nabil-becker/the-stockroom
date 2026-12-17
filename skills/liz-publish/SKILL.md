---
name: liz-publish
description: Publishes an HTML page, a zip bundle or a folder to the workshop's publish host and hands back a temporary URL that opens after the usual OpenBao SSO sign-in. Use when the user wants to see or share an HTML page, report, diagram or explainer the agent made, or asks to publish, present or show one.
allowed-tools: Read, Glob, mcp__workshop-secrets__run_with_secret
metadata:
  version: "1.1.1"
  tier: primitive
---

# Publish a page to the workshop's publish host

Adapted from the liz stockroom's publish skill. The host takes one HTML page, or a bundle of
files, and serves it at a temporary URL under the workshop's domain
(`https://publish.lab.thelizardslut.fans` by default). This skill publishes whatever HTML it is
given: a page you wrote, a report, an Archify diagram. It does not make the page.

## How it signs in

The post carries a **publish token held in OpenBao** (`secret/agent/publish`, field `token`), not
a person's identity. Run the script through the `workshop-secrets` MCP so the token is injected
and you never see it:

- tool `run_with_secret`, env `{"PUBLISH_TOKEN": "agent/publish#token"}`;
- command `python3 <skill folder>/scripts/publish.py <page.html | bundle.zip | folder>`.

If the secret is missing or the MCP is not available, say so and stop. **Never** read the token
any other way, print it, or post with another tool (`curl`, a browser). Viewing the page needs
the viewer's own OpenBao SSO sign-in, which is the user's.

## Make a page that will show

Pages are served under a Content-Security-Policy:

| Works | Does not work |
|---|---|
| Inline `<script>` and `<style>` | A library, font or image loaded from a CDN or any other host |
| `data:` and `blob:` URLs | `fetch`, XHR or WebSocket calls to anywhere |
| The bundle's own files, by relative path | Frames (`<iframe>`) and forms that post somewhere |

A page that loads a library from a CDN shows broken: inline it, or put it in the bundle and use a
relative path.

**One page** is a single `.html` file with everything inline. **A bundle** is a folder, or a
`.zip` of one: `index.html` at the root, every other file inside the folder by relative path, no
links, at most 2000 files, 128 MiB unpacked, 32 MiB as posted. The server only refuses paths
that leave the folder, links and oversize posts; whether the bundle works is yours to check.

## Publish

```sh
python3 <skill folder>/scripts/publish.py <page.html | bundle.zip | folder>
```

(Find the folder with Glob, `**/liz-publish/**/publish.py`, when it is not known.)

The script posts to the host's **API v2** (`/api/v2/artifacts`), which needs a **title** and
**tags** for a new page. Both have defaults, so the command above works, but a good title and
tags make the page findable on the workshop homepage; pass them when you know them:

```sh
python3 <skill folder>/scripts/publish.py report.html --title "Q4 cost report" --tags agent,report,finance
```

| Option | Rule | Default |
|---|---|---|
| `--title` | at most 200 characters | the page's `<title>`, else its first `<h1>`, else the file or folder name |
| `--tags` | comma separated, at most 10, each at most 40 characters, lowercased | `agent` and `page` (or `bundle`) |
| `--summary`, `--author`, `--source` | optional; at most 500, 100, 200 characters | none |

The script checks these limits before posting (exit 2). A tag or title the host refuses is a 422.

- A folder is zipped in memory; names starting with a dot are left out, and the script says how many.
- On success it prints `{"id": "...", "url": "...", "expires": "..."}` on one line.
- If the response carries a `deprecated` notice, the script prints it to stderr: tell the user, and open an issue for the skill.
- On a refusal it prints `Refused: HTTP <status>: <error>` to stderr and exits non-zero. Nothing is retried.

| Exit code | Meaning |
|---|---|
| 0 | Published |
| 1 | The server refused, or could not be reached |
| 2 | The input or the token is not usable; nothing was posted |

| Refusal | What to do |
|---|---|
| 401 | The token was not accepted: tell the user; do not retry |
| 404 | The id has expired: post again without `--id` |
| 410 | The API version is retired: the skill needs updating; tell the user |
| 413 / 415 / 422 | Fix the page or bundle (smaller, an `.html` or `.zip`, bundle rule) |

`PUBLISH_HOST` (a host name, not a URL) posts elsewhere.

## A new version: overwrite, never a second page

Keep the `id` from the first post for the rest of the session and post every later version with
`--id <id>`. The page is replaced whole at the same URL and its lifetime starts again. A
replacement needs no title or tags: the host keeps the old ones, and any you pass override only those.

**Whoever holds the id can replace the page, and the URL contains it.** Give the URL to the user
only; never put the id or URL in a commit, issue, pull request, log or message to another agent
unless the user asks.

## What to tell the user

The URL; when it expires (12 hours from the last post, and gone when the pod restarts); that it
opens only after the workshop's SSO sign-in on the LAN or Tailscale; and that whoever has the
URL can replace the page.

## Guardrails

- Publish only what the user would want others on the workshop to see: no credentials, personal
  details or client data.
- One post per version. Do not retry a refusal without changing what caused it.
