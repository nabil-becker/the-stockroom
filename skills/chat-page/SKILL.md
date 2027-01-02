---
name: chat-page
description: "Make a visual or shareable result from a chat session: hand-write one self-contained HTML page and publish it to the private host with Estate tools estate_publish_page, only after the user's explicit y for exactly that page. Use when a chat user (or the chat itself) asks to 'show me a page/diagram' or wants something to look at or share from a chat. This chat has no archify and no liz-publish — never name them as options or claim they ran; if the request exceeds a hand-written page (archify-grade C4/ERD, repo tracing, bundles, video), say so plainly and point to the desktop/lockbox opencode route."
allowed-tools: Estate tools estate_publish_page
metadata:
  version: "1.0.0"
  tier: primitive
---

# A page from a chat session

A chat session has no CLI: no archify, no liz-publish, no bundles, no video. It does have Estate
tools, and one of them publishes a page. This skill is the recipe for going from "show me a
page/diagram" in a chat to a link the user can open. It is for the agents that build on or for
the chat harness (the webui/action-client), and for the desktop/lockbox Veronicas when they work
with one.

## When

A chat user — or the chat itself, on its own judgement — wants a **visual or shareable result**
from a chat session: "show me a page", "can I see a diagram", "make me something to look at".
If the user just wants an answer in chat, answer in chat; this skill is only for when a page is
the deliverable.

## Steps

1. **Confirm the request fits one self-contained page.** One HTML file, everything inline. If it
   does not fit (step 4), stop here and say so.
2. **Hand-write the page.** Inline CSS, inline SVG for diagrams. No external assets you cannot
   inline (no CDN fonts, images or libraries — inline them or drop them). No JavaScript unless it
   is trivial. At most 5 MiB. A page that loads from another host shows broken; do not write one.
3. **Publish only after the user's explicit y for exactly this page.** Show the user what the
   page will be (what it shows, that it goes to the private host, that it expires) and ask. One
   `y` authorises one `estate_publish_page` call for exactly that page — never a presumed yes,
   never a different page, never a second call. Use the host default ttl (at most 7 days). The
   token never enters the chat.
4. **If the request exceeds a hand-written page, say so plainly.** An archify-grade C4/ERD with
   repo tracing, a bundle, a video: name the desktop/lockbox opencode route instead ("run that in
   the desktop opencode / lockbox session, where archify and liz-publish exist"). Never fake the
   output, never claim `archify` or `liz-publish` ran, never present a hand-written sketch as the
   archify result.
5. **Never publish secrets or other people's data.** Nothing you would not want sitting in a
   cache: no tokens, keys or credentials (even "obviously fake" ones), no other people's personal
   data, nothing client-confidential. The page expires on the host's schedule, not on yours.
6. **After publishing, hand back the link.** One line: the link, what it shows, when it expires.
   If the publish fails, say so and show the error; do not retry silently more than once.

## The reverse pointer

The chat-side guidance lives in `estate.help` (the-workshop, `kubernetes/apps/action-client/server.py`,
"Showing things to the user"), which tells the chat model the same: hand-write the page, publish
with `estate_publish_page` after the user's `y`, no archify and no liz-publish in chat. Keep the
two consistent — if one changes, change the other in the same change.

## What not to do

- Do not name archify or liz-publish as options in a chat, and do not claim either ran.
- Do not publish without the user's explicit y for exactly that page, and do not publish a
  different page than the one the user said y to.
- Do not publish secrets, other people's personal data, or client-confidential material.
- Do not build a bundle, a video or a multi-page site from a chat; point to the desktop/lockbox
  opencode route instead.
- Do not ask the user to run anything themselves to make the page — you make it, you publish it,
  you hand back the link.
