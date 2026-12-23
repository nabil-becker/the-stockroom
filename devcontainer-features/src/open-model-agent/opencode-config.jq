# The system-wide opencode config, built by install.sh with `jq -n -f` so no option value can break
# the JSON. Arguments: endpoint, model, smallModel, keyenv, keyfile, provider, only ("true"/"false").
# Holds the endpoint, the model names and a REFERENCE to the key ({file:...} or {env:...}), never a
# key: opencode substitutes it at run time. Keys follow the opencode 1.x schema, which 2.x still reads.
($provider + "/") as $p
| ([$model, $smallModel] | map(select(. != "")) | unique) as $models
| {
    "$schema": "https://opencode.ai/config.json",
    update: "disable",
    autoupdate: false,
    share: "disabled",
    provider: {
      ($provider): {
        npm: "@ai-sdk/openai-compatible",
        name: "Open-model endpoint",
        options: (
          { baseURL: $endpoint }
          + (if $keyfile != "" then { apiKey: ("{file:" + $keyfile + "}") }
             elif $keyenv != "" then { apiKey: ("{env:" + $keyenv + "}") }
             else {} end)
        ),
        models: (reduce $models[] as $m ({}; . + { ($m): { name: $m } }))
      }
    }
  }
  + (if $model != "" then { model: ($p + $model) } else {} end)
  + (if $smallModel != "" then { small_model: ($p + $smallModel) } else {} end)
  + (if $only == "true" then { enabled_providers: [$provider] } else {} end)
