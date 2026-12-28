#!/bin/bash
# Scenario 'gateway' (see scenarios.json): a gateway that serves role names, a small model, the key
# from a file, and only this provider enabled (the default).
set -e
# shellcheck disable=SC1091  # provided by the devcontainer CLI at test time
source dev-container-features-test-lib

conf=/usr/local/share/open-model-agent/opencode.json

check "provider id and endpoint written" jq -e '.provider.workshop.options.baseURL == "http://gateway.example.invalid/v1" and (.provider | keys == ["workshop"])' "$conf"
check "main and small model written" jq -e '.model == "workshop/planner" and .small_model == "workshop/executor" and (.provider.workshop.models | keys == ["executor", "planner"])' "$conf"
check "key is a file reference, not a value" jq -e '.provider.workshop.options.apiKey == "{file:~/.config/open-model-agent/key}"' "$conf"
check "only this provider is enabled" jq -e '.enabled_providers == ["workshop"]' "$conf"
check "sharing and updates are off" jq -e '.share == "disabled" and .update == "disable" and .autoupdate == false' "$conf"
check "setup reports the missing key file" bash -c "open-model-agent-setup | grep -F 'key file' | grep -F 'missing'"
check "write a dummy key file" bash -c "mkdir -p ~/.config/open-model-agent && printf 'dummy\n' >~/.config/open-model-agent/key"
check "setup reports the key file, not its content" bash -c "out=\$(open-model-agent-setup) && echo \"\$out\" | grep -F 'is present' && ! echo \"\$out\" | grep -F dummy"
check "setup names the provider and small model" bash -c "open-model-agent-setup | grep -F 'provider workshop (only workshop enabled)' | grep -F 'small model workshop/executor'"
check "opencode lists only the gateway's models" bash -c "[ \"\$(OPENCODE_CONFIG=$conf ANTHROPIC_API_KEY=decoy OPENAI_API_KEY=decoy opencode models | grep / | cut -d/ -f1 | sort -u)\" = workshop ]"

reportResults
