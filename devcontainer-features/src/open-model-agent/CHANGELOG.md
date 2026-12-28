# Changelog

All notable changes to this Feature, newest first, in the form of
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Each entry says what changed for a user
of the Feature and whether they must act (an option renamed, a task removed, a rebuild needed).
The version in `devcontainer-feature.json` is bumped in the same change that adds its entry
here; `task lint` fails when the entry is missing.

## [0.2.0] - 2026-12-23

### Added

- Options to point opencode at a gateway that serves role names (agentgateway, LiteLLM):
  `providerId` (default `open-model`), `smallModel` (opencode's `small_model`, for titles and
  summaries) and `apiKeyFile` (key read from a file at run time, such as a mounted Secret; wins
  over `apiKeyEnv`). The check task reports the provider, both models and whether the key is
  there, never its value, and sends the key to the endpoint through stdin, not the command line.

### Changed

- `onlyThisProvider` (default `true`) enables only this Feature's provider. Before, opencode also
  offered its built-in providers to any key in the environment and its own free hosted models,
  which send prompts to a third party.

Action: none for most. To keep opencode's other providers (`/connect`), set
`onlyThisProvider: false`.

## [0.1.1] - 2026-12-04

### Changed

- The vendored `dcf-persist` gains the home fallback of ADR-0098, but this Feature opts out
  (`DCF_PERSIST_FALLBACK=0`): where no mount backs `/var/lib/devcontainer-features/open-model-agent`
  (Envbuilder, so Coder), models and opencode's state stay in the container and are re-pulled
  after a restart rather than fill the home volume. No change with the devcontainer CLI.

Action: none. To keep models across restarts on Coder, mount a volume at that path (see NOTES).

## [0.1.0] - 2026-12-01

### Added

- First release: [opencode](https://opencode.ai) 1.19.6 pinned (SHA-256 in `digests.txt`; other versions are checked against the digest on the release page or the `sha256` option), pointed at an OpenAI-compatible endpoint through the `endpoint`, `model` and `apiKeyEnv` options. The system-wide config is `/usr/local/share/open-model-agent/opencode.json`, found through `OPENCODE_CONFIG`; the API key is read from an environment variable at run time and never written. Updates and session sharing are off. Installs system-wide, so it works when Envbuilder or the devcontainer CLI builds the image and the remote user is created later. Tasks `open-model-agent:version`, `:check`, `:run` and `:models`. Includes the local runtime: Ollama (pinned, SHA-256 checked) installed with `localRuntime` (default on) and started as the remote user at container start on 127.0.0.1:11434, so the default endpoint works with no setup; set `localRuntime: false` for a remote endpoint. Models are never in the image: they are pulled at run time into `OLLAMA_MODELS`, inside the Feature's one volume `open-model-agent-<id>` at `/var/lib/devcontainer-features/open-model-agent`, which also keeps opencode's own config, data, cache and state and the Feature's logs through symlinks made at run time (Envbuilder does not mount it: the Coder template must, see NOTES), by `pullOnStart` (default on; `false` stops the automatic download, `OPEN_MODEL_AGENT_PULL=0` skips it for one start; background, default model `qwen3:4b`, 2.5 GB, CPU-friendly) or `task open-model-agent:pull`. Tasks `serve`, `pull` and `logs`. Add the Feature, rebuild and start; the first start downloads the model.
