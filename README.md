# the-stockroom

The stockroom packages artifacts for other repositories. The [Dev Container
Features](devcontainer-features/README.md) keep their existing
`ghcr.io/nabil-becker/devcontainer-features/<id>` references.

## Workstation environment

The dev container in `.devcontainer/` is infrastructure as code: every machine builds the same
environment from what is committed.

- `Dockerfile` pins the base image and the uv and ShellCheck images by tag and digest.
- `devcontainer.json` references every Feature by its exact version (`name:1.2.3`) and gives
  every option that picks a tool version an exact value; `devcontainer-lock.json` pins each
  Feature's digest. Coder builds with envbuilder, which ignores the lock and caches a Feature's
  install by its reference, so a major tag (`name:1`) would keep an old release after a rebuild. The lint tools (ShellCheck, yamllint,
  PowerShell with Pester and PSScriptAnalyzer) match the collection's lint toolchain; yamllint comes
  from a local Feature (`.devcontainer/features/yamllint`), since the published one's pipx fails under envbuilder.
- `.python-version` and `uv.lock` pin Python (3.14, installed by uv) and the Python tools.
  Post-create runs `task env:setup`, which syncs `.venv` from `uv.lock`; run it again after
  pulling a `uv.lock` change.

`task env:check` verifies those pins. Inside the container it also reports a container built
from an older definition (run `task devcontainer:rebuild` on the host) and a `.venv` that no
longer matches `uv.lock`. The Workstation workflow rebuilds the container with
`--frozen-lockfile` for each change.

The stockroom's default agent is `stella`, using Claude Code's `auto` permission mode.
The collection's separate `mesh` proof-of-concept agent is retired; existing
persisted mesh files are not changed by the template update and must be reviewed
before restarting an existing spoke.

The root workspace's Facilitator Feature keeps its named volume when mounted.
On Coder, where Envbuilder omits Feature mounts, on-create links its state
to the persistent workspace home. It refuses to replace a nonempty unmounted
state directory.
Every start runs `dcf-persist` (from the Features, ADR-0098) on the gh, git,
claude-code, component-registry, openbao and sign-packet state folders: without a
mount it links each to `~/.local/state/devcontainer-features/<id>`; it skips real
mounts and never fails.
Copilot's state is not in that list: `copilot-home` (its Feature) links it to `~/.copilot`.
After the facilitator spoke starts, post-start runs `task component-registry:refresh` so Copilot and
Claude Code get the registry's skills and instructions again (Envbuilder runs no Feature
hook); it is non-fatal and runs last because it may take minutes on a slow home volume.

The root workspace is node `0-stockroom`, a spoke of the Primary hub (trust
domain `cluster.local`), exposing only `stella`. Post-create writes `mesh.yml`
into the persistent state folder (`FACILITATOR_MESH_FILE`) only when it is
absent, so the old Git-ignored `.devcontainer/mesh.yml` is no longer read; the one edit to an
existing file adds `policies: starter` when it has no `policies:` block (facilitator 0.9.4's
`node join` needs one).
Post-start brings the infrastructure up and registers `stella`; neither step
can stop the workspace from starting. Starting `stella` wires her to the facilitator
(claude-code 1.15.1 from ghcr: the shared `facilitator` MCP entry, and `FACILITATOR_HANDLE` and
`FACILITATOR_TOKEN` in her process environment only). Joining is the Engineer's
act: `facilitator node invite` on the hub, then here `facilitator node join`
and an infrastructure restart. Tests: `python3 .devcontainer/test-facilitator-spoke.py`.

Dependabot proposes Feature, image, `uv.lock` and Actions updates weekly. Bump a Feature's tool
version by hand (for a shared lint tool, in `devcontainer-features/.devcontainer/` too). After
adding or removing a Feature, run `devcontainer build --workspace-folder .` to refresh the lock,
add the Feature to `VERSION_OPTIONS` in `tools/environment/check.py`, and commit the lock. Add a
Python tool with `uv add <package>==<version>` and commit `uv.lock`.

The Node Feature (an exact LTS version) is there for skills that ship Node scripts, such as
archify's `bin/*.mjs`.

## Personal skill set

The component-registry Feature resolves `.devcontainer/registry.yml` into the skills every agent
gets. A published Agent Skills repository joins it as a layer with `format: skills`
(component-registry 2.3.0, ADR 0097). For example, archify, pinned to one commit:

```yaml
layers:
  - id: archify
    at: /
    sources:
      - kind: git
        url: "https://github.com/tt-a1i/archify"
        commit: 3dccf81688933b5a019b2487c806ccf2c54e840b
        path: archify  # the folder that holds SKILL.md; delivered as the skill archify
        format: skills
```

The stockroom offers Agent Skills under `skills/<name>/`, versioned as the artifact type `skills`
(`metadata.version` in `SKILL.md`). `pr-lifecycle` is the first: a generic `SKILL.md` plus
`references/the-stockroom.md` for this repo. Any repo, this one included, takes it with
`format: skills` (`kind: path, path: skills` here; a `git` source with `path: skills/pr-lifecycle`
elsewhere). [`skills/README.md`](skills/README.md) lists them by tier and says which skill may use
which; `task skills:check` enforces it.

`archify-artifact` turns an idea or a spec into an archify diagram or one-page explainer that
reuses shared parts reviewed once per archify version. With the claude-artifacts tools it
publishes a private Claude artifact; elsewhere (Copilot CLI) it leaves the page in a local folder.
It pins the same archify commit as the `archify` layer above: bump both together and review the
shared parts again. Its script tests run with `task skills:test` (one file:
`node --test skills/<name>/scripts/<file>.test.mjs`).

Component-registry 2.2.0 and earlier refuse `format` and resolve nothing. So the order is: release
component-registry 2.3.0, bump the workstation's pin and refresh `devcontainer-lock.json`, then
add the layer.

### Personal artifacts

`personal/<name>/` holds one person's own artifacts, apart from the shared ones. Nothing in this
repo's registry lists uses it, so a clone does not install it. The folder stands alone, so it can
move to another repo later.

`personal/nabil/instructions/AGENTS.md` holds the owner's agent instructions. Personal
skills would go in `personal/<name>/skills/`; the version tasks do not cover them, and there are none
now. To use the instructions in any repo, copy [`personal/nabil/nabil.yml`](personal/nabil/nabil.yml) to
`.devcontainer/registry.d/ignore.nabil.yml` and keep that file out of git (this repo ignores
`ignore.*`; elsewhere add it to `.git/info/exclude`). It adds them as a `git` layer and,
through component-registry `outputs:` (2.6.0, ADR 0100), writes them to
`$COPILOT_HOME/copilot-instructions.md` and to the Claude Code user rule
`$CLAUDE_CONFIG_DIR/rules/registry.md`. The registry never overwrites a file it did not write;
`task component-registry:explain -- outputs` says what it did.

`personal/nabil/hooks/` holds Claude Code hooks that keep session notes through compaction. The
registry does not install them. Run this once per workspace, from a clone of this repository:

```sh
python3 personal/nabil/hooks/install.py
```

It copies `session-notes.py` to `$CLAUDE_CONFIG_DIR/hooks/` (`~/.claude/hooks/` if that is unset)
and adds two hooks to the user `settings.json`: one tells the compaction summary what to keep, one
reminds the agent afterwards where the notes and transcript are. Run it again after the script
changes.

## Artifact versions

Each independently versioned artifact has a [Semversioner](https://github.com/raulgomis/semversioner)
history under `versions/<type>/<id>/.semversioner/`, outside the packaged files.
The imported baselines preserve the existing versions; earlier release notes stay in
the artifact changelogs. There is no stockroom-wide version.

The version tasks run the pinned Semversioner with `uv run --locked`, which syncs `.venv`
from `uv.lock` first. The dev container includes uv; elsewhere, install
[uv](https://docs.astral.sh/uv/) (it fetches the Python in `.python-version`).

From the repository root, record a changeset with the code it describes:

```sh
task version:change ARTIFACT=devcontainer-features/go-task TYPE=patch DESCRIPTION="Fix task discovery"
task version:status ARTIFACT=devcontainer-features/go-task
```

When preparing a release, run `task version:prepare ARTIFACT=devcontainer-features/go-task`.
Semversioner combines that artifact's pending changes, takes the highest bump, and the task
updates the packaging version and changelog. For Features, run `task devcontainer-features:docs`
and update any version assertions. Review and commit the changes. `task version:check` checks
for drift; **prepare never tags, pushes or publishes**.

`task version:check` compares every artifact's packaging version with its Semversioner history and fails on drift. Pass `--scope <type-or-key>` to check a single artifact or artifact type, and `--ready` to also refuse an artifact that still has pending changes; the `artifact-versions` workflow uses both options to gate publication.

Use `bundles/facilitator` for the application version shared by its tarballs and node image;
`devcontainer-features/facilitator` is the installer's separate version. A new bundle default
also needs a Feature changeset. For `components/participant`, run
`task devcontainer-features:components:sync` after preparing the component and record a change
for each Feature that vendors it.

Feature manifests and component `COMPONENT_VERSION` files are discovered automatically.
Seed `versions/<type>/<id>/.semversioner/<current-version>.json` with `[]` for an
existing artifact (an imported baseline, not a new release). For a new Feature, start
the manifest and baseline at `0.0.0`; prepare a `major` changeset for its first `1.0.0`.
For a new artifact type, add its native version field to `inventory()` in
`tools/versioning/artifacts.py`, include that file in the Artifact versions CI path
filter, and gate publication on `check --scope <type-or-key> --ready`.
