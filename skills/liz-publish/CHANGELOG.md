# Changelog

## [1.5.0] - 2026-12-28

- Say how to publish from a locked workspace, through `task dev:publish` (#569).

## [1.4.0] - 2026-12-26

- Add --group <head id> to post a new page as a subpage of a group, refused with --id (#515).

## [1.3.0] - 2026-12-24

- Add --ttl (seconds or -1 to keep), --list and --delete; the --public warning now says public pages are on the internet (#426).

## [1.2.0] - 2026-12-24

- Add --public to post to the public-ready instance (no login to view, 2 hours), with its own token and an explicit --confirm-public (#94).

## [1.1.1] - 2026-12-17

- Declare the skill's tier and the skills it uses (#208).

## [1.1.0] - 2026-12-14

- Post to API v2 with title and tags (defaults from the page), print a deprecated notice, document it.

## [1.0.0] - 2026-12-11

- First release: adapted from the liz stockroom's publish skill. Posts with an OpenBao-held token
  injected by the workshop-secrets MCP instead of an Entra sign-in, to the workshop's own domain.
