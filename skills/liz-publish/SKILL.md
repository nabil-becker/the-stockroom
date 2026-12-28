---
name: liz-publish
description: Publishes an HTML page, a zip bundle or a folder to the workshop's publish host and hands back a URL that opens after the usual OpenBao SSO sign-in, or, with --public and the user's yes, one that opens without a login. Pages expire unless kept with --ttl -1; --list and --delete manage them. Use when the user wants to see or share an HTML page, report, diagram or explainer the agent made, or asks to publish, present or show one.
allowed-tools: Read, Glob, mcp__workshop-secrets__run_with_secret
metadata:
  version: "1.5.0"
  tier: primitive
---

# Publish a page to the workshop's publish host

Adapted from the liz stockroom's publish skill. The host takes one HTML page, or a bundle of
files, and serves it at a temporary URL under the workshop's domain
(`https://publish.lab.thelizardslut.fans` by default). This skill publishes whatever HTML it is
given: a page you wrote, a report, an Archify diagram. It does not make the page.

## In a locked workspace: use `task dev:publish`

If `task --list` shows `dev:publish` (the workshop's locked Coder workspace), you hold no publish
token and the script below does not work. Do not look for one. Run:

```sh
task dev:publish FILE=/workspaces/<path>/page.html TITLE="Q4 cost report"
```

It prints the URL. The rules there differ from the rest of this skill:

- one HTML page with everything inline, at most 5 MiB; no folder or zip;
- private only: no public page, and no kept page (`TTL=<seconds>`, at most 7 days);
- every publish is a new page with a new URL: no replace, group, list or delete;
- the page runs in a sandboxed frame: no links out, no downloads and no browser storage (guard
  `localStorage` with `try`).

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
| `--ttl` | seconds the page lives, 1 to 2592000 (30 days), or `-1` to keep it until deleted | the host's: 12 hours (public 2 hours); on `--id`, the page's own |

The script checks these limits before posting (exit 2). A tag or title the host refuses is a 422.

- A folder is zipped in memory; names starting with a dot are left out, and the script says how many.
- On success it prints `{"id": "...", "url": "...", "expires": "...", "kept": false}` on one line. A kept
  page (`--ttl -1`) has `"expires": null, "kept": true`.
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

## How long a page lives (`--ttl`)

Pages **expire by default**; keeping one is opt-in. Use `--ttl -1` only when the user asks for a page
that stays, and tell them it stays until someone deletes it. A finite `--ttl` above 30 days, `0`, or a
negative number other than `-1`, is refused before anything is posted (exit 2).

## List and delete (`--list`, `--delete <id>`)

```sh
python3 <skill folder>/scripts/publish.py --list            # the pages on the instance, as JSON
python3 <skill folder>/scripts/publish.py --delete <id>     # removes the page, and a group's subpages
```

Both use the same token as posting (add `--public` for the public instance; no `--confirm-public`
needed) and post nothing. `--delete` of an unknown id is `Refused: HTTP 404`. People can also see and
delete pages on the home portal's published pages card.

## A group of pages (`--group <head id>`)

Use a group for a bundle of related pages, such as a proposal head page plus one subpage per phase.
Publish the head first, keep its id, then post each subpage with `--group <head id>`:

```sh
python3 <skill folder>/scripts/publish.py proposal.html --title "Proposal"           # prints the head's id
python3 <skill folder>/scripts/publish.py phase-1.html --group <head id> --title "Phase 1"
```

- The group shares **one lifetime**: a post to any member renews them all. `--delete <head id>` removes the group.
- `--group` goes on a subpage's **first post only**, never with `--id` (exit 2). To replace a
  subpage, post it with its own `--id`.
- The host refuses a subpage as a head (422) and an unknown or expired head (404).

## A public page (`--public`)

The workshop has a second, public-ready instance (the-workshop ADR 0020). Its pages open
**without a login** for anyone **on the internet** with the URL, and live **2 hours** unless `--ttl`
says otherwise. Use it only when the user asks for a public page.

1. Tell the user that anyone with the URL can view the page without a login, and that the page
   holds whatever is in it. Wait for their yes.
2. Run the script through `run_with_secret` with env
   `{"PUBLISH_PUBLIC_TOKEN": "agent/publish-public#token"}` and the flags
   `--public --confirm-public`. Pass `--confirm-public` only after the yes.

```sh
python3 <skill folder>/scripts/publish.py page.html --public --confirm-public --title "..."
```

- Without `--confirm-public` it warns and posts nothing (exit 2). `--public` never sends the
  private token.
- It posts over plain HTTP inside the cluster, to
  `web-publish.web-publish-public.svc.cluster.local:8081` (posting has no Ingress).
  `PUBLISH_PUBLIC_HOST` may point at a cluster service or a local port-forward (`127.0.0.1`)
  only; any other host is refused.
- The URL it returns is under `https://pub.thelizardslut.fans/a/`.

## A new version: overwrite, never a second page

Keep the `id` from the first post for the rest of the session and post every later version with
`--id <id>`. The page is replaced whole at the same URL and its lifetime starts again (a kept page
stays kept; `--ttl` changes it). A
replacement needs no title or tags: the host keeps the old ones, and any you pass override only those.

**Whoever holds the id can replace the page, and the URL contains it.** Give the URL to the user
only; never put the id or URL in a commit, issue, pull request, log or message to another agent
unless the user asks.

## What to tell the user

The URL; when it expires (12 hours from the last post by default, 2 hours for a public page, or
the `--ttl` given; a kept page never expires); that it opens only after the workshop's SSO sign-in
on the LAN or Tailscale (a public page: without a login, to anyone on the internet); and that
whoever has the URL can replace the page.

## Guardrails

- Publish only what the user would want others on the workshop to see: no credentials, personal
  details or client data.
- One post per version. Do not retry a refusal without changing what caused it.
