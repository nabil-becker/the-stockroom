# Changelog

## [2.5.0] - 2026-12-18

- Gather the session's stake notes (transcript lines and open note files) before the passes, run each through them, move processed files to done/, and list every note with its outcome (#318).

## [2.4.0] - 2026-12-18

- Count repeats: search open and closed sub-issues, comment on an open match, reopen a closed one-off; file a first-time one-off, then close it as not planned (#73).
- File each finding under the artifact tracker it feeds, not the story; only findings that feed no artifact yet go under the story (#73).

## [2.3.0] - 2026-12-17

- Add a strict flow: states, checks, retry limits and a stuck gate (#235).

## [2.2.2] - 2026-12-17

- Point answer corrections at the default prompt; operator-style is merged into it (#222).

## [2.2.1] - 2026-12-17

- Declare the skill's tier and the skills it uses (#208).

## [2.2.0] - 2026-12-14

- Runs unattended as the last act of a session: no prompts between passes; pass 5 writes self-contained briefs for the next agent instead of building (#127).

## [2.1.0] - 2026-12-14

- Reworked as an end-of-session loop of passes (friction, open items, workflows, patterns, build); dropped cross-session scope (#123).

## [2.0.0] - 2026-12-14

- Renamed from chronicle-friction. Mines session transcripts across harnesses (process mining), not only the current session; adds reference/mining.md and a pattern kind (#121).

## [1.1.1] - 2026-12-14

- Quote the SKILL.md description so the frontmatter parses (#115).

## [1.1.0] - 2026-12-14

- State up front that the goal is the story's artifacts; read the artifact checklist, tag each friction item `feeds: <artifact>` (#112).

## [1.0.0] - 2026-12-14

- First release: a harness-agnostic chronicle that files session friction as sub-issues of the open story (#98, story #73).
