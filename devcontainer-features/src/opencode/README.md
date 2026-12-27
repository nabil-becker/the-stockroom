
# OpenCode (opencode) (opencode)

OpenCode (https://opencode.ai) as a member of this collection's ecosystem: adds agent-adapter-opencode (new, resume, run-once, and skills and skills-show: the component registry's skills into OpenCode's own config folder, and for what one agent alone resolves, a folder its sessions read through skills.paths) and the participants option (the participant component, for agents with cli: opencode). Installs no opencode binary: the base image, the repository or another Feature (such as open-model-agent) does. Never logs in and never stores a token. Plus the Feature Taskfile.

## Example Usage

```json
"features": {
    "ghcr.io/nabil-becker/devcontainer-features/opencode:1": {}
}
```

## Options

| Options Id | Description | Type | Default Value |
|-----|-----|-----|-----|
| installTaskfile | Also install this Feature's Taskfile into /usr/local/share/go-task/includes.d so its tasks appear under the <id>: namespace of a root Taskfile that includes /usr/local/share/go-task/features.yml (see the go-task Feature). | boolean | true |
| participants | Install the participant component: the agent list (.devcontainer/participants.yml or PARTICIPANTS_FILE), the agents command and the agents:* tasks, which call agent-adapter-opencode for an entry with cli: opencode. One copy in /usr/local/lib/dcf-participant, shared with claude-code and copilot, whichever installs it (the newest wins). An opencode participant is on-demand or ephemeral, never resident. | boolean | false |

## How it fits

```text
  opencode binary (image, repository or open-model-agent; not installed here)
                          ^
  participant component <-- agent-adapter-opencode <-- dcf-registry handover (component-registry)
  (participants: true)                |
                                      v
                    ~/.config/opencode/  (skills/, registry-agents/, AGENTS.md)
```

| Data | Where it lives | Storage tier |
| --- | --- | --- |
| Registry skills: shared ones in `skills/`, each agent's own in `registry-agents/<agent>.<sum>/`, each copy marked `.component-registry` | `${XDG_CONFIG_HOME:-~/.config}/opencode`; this Feature declares no volume | 4 working set |
| Agent list (with `participants: true`) | `.devcontainer/participants.yml` in the repository | 1 git |
| Leases and start markers (with `participants: true`) | `/var/lib/devcontainer-features/agents`, not a volume | 4 working set |
| Login and session history | OpenCode's own folders; this Feature neither keeps nor reads them | not handled |

Tiers are the four of ADR 0045: 1 git, 2 shared folder, 3 personal folder, 4 working set (rebuildable only).

Used in: none yet.

## What it adds

`agent-adapter-opencode`, so the [component registry](../component-registry) and the participant
component treat OpenCode as they treat Claude Code and Copilot CLI.

This Feature installs **no opencode binary**. Install it in the image, in the repository, or with
[`open-model-agent`](../open-model-agent).

## Skills

```bash
dcf-registry resolve
dcf-registry handover opencode
```

(`task opencode:skills` is the second line.) Shared skills go into
`${XDG_CONFIG_HOME:-~/.config}/opencode/skills`. What one agent alone resolves goes into a folder the
adapter adds to `skills.paths` when it starts that agent. Folders the registry did not write are
never touched. Restart a running session to read a change (2.x: `opencode service restart`).

A container that hands skills to Claude Code already shows them to OpenCode, which reads
`~/.claude/skills` unless `OPENCODE_DISABLE_EXTERNAL_SKILLS` is set (1.x).

## Personal instructions

An output in the layer list (component-registry 2.9.0 or later):

```yaml
outputs:
  - file: AGENTS.md
    to: $XDG_CONFIG_HOME/opencode/AGENTS.md
```

With `XDG_CONFIG_HOME` unset this is `~/.config/opencode/AGENTS.md`.

## Agent definitions

With `participants: true`, an agent with `cli: opencode` gets its registry definition's skills and
model. OpenCode names a model `provider/model`, so set `model.opencode` in the definition.
An opencode participant is on-demand or ephemeral, never resident.

## Versions

Checked by hand on OpenCode 1.19.6 and 2.6.7 against a local fake model provider: the skills,
global `AGENTS.md` and model reach the request. With 2.x, a start that passes an agent's skills or
model uses `--standalone`, since its shared background server does not see a client's environment.

## Changes

### [1.0.0] - 2026-12-27

- First release: agent-adapter-opencode (the component registry's skills and agent definitions for OpenCode, new, resume, run-once), the participants option and the Feature Taskfile; installs no opencode binary.

The full history is in [CHANGELOG.md](https://github.com/nabil-becker/the-stockroom/blob/main/devcontainer-features/src/opencode/CHANGELOG.md).

---

_Note: This file was auto-generated from the [devcontainer-feature.json](https://github.com/nabil-becker/the-stockroom/blob/main/devcontainer-features/src/opencode/devcontainer-feature.json).  Add additional notes to a `NOTES.md`._
