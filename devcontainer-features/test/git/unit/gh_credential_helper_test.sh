#!/usr/bin/env bash
# Docker-free test of setup_gh_credential_helper in src/git/git-setup.sh: with gh installed, the
# global git config gets `!gh auth git-credential` as the credential helper for github.com, so a
# plain `git push` and `git fetch` work in a workspace that has gh signed in but no git login.
# The function is cut out of git-setup.sh and run against a throwaway global config. Part of
# `task lint` (`task test:git-unit`). SETUP_SH points the test at another copy of git-setup.sh.
set -u
exec </dev/null

here="$(cd "$(dirname "$0")" && pwd)"
setup_sh="${SETUP_SH:-$here/../../../src/git/git-setup.sh}"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

pass=0 fail=0
check() { # <name> <expected> <actual>
  if [ "$2" = "$3" ]; then pass=$((pass + 1)); echo "ok   - $1"
  else fail=$((fail + 1)); echo "FAIL - $1 (expected '$2', got '$3')"; fi
}

bash="$(command -v bash)"
mkdir -p "$T/withgh" "$T/nogh"
printf '#!/bin/sh\nexit 0\n' > "$T/withgh/gh"
chmod +x "$T/withgh/gh"
ln -s "$(command -v git)" "$T/withgh/git"
ln -s "$(command -v git)" "$T/nogh/git"

sed -n '/^setup_gh_credential_helper()/,/^}/p' "$setup_sh" > "$T/fn.sh"
check 'git-setup defines setup_gh_credential_helper' yes "$([ -s "$T/fn.sh" ] && echo yes || echo no)"

run() { # <bin dir> <option value>
  # shellcheck disable=SC2016  # expansion is meant to happen inside the inner bash
  GIT_CONFIG_GLOBAL="$T/gitconfig" PATH="$1" "$bash" -c 'set -euo pipefail; gh_credential_helper="$3"; . "$1"; setup_gh_credential_helper' _ "$T/fn.sh" "$1" "$2" 2>&1
}
helpers() { GIT_CONFIG_GLOBAL="$T/gitconfig" git config --global --get-all 'credential.https://github.com.helper' 2>/dev/null; }

check 'option false: not configured' 'gh credential helper: not configured' "$(run "$T/withgh" false)"
check 'option false: nothing written' '' "$(helpers)"
check 'gh missing: skipped' 'gh credential helper: gh not installed (skipped)' "$(run "$T/nogh" true)"
check 'gh missing: nothing written' '' "$(helpers)"
check 'gh present: set' 'gh credential helper: set for github.com' "$(run "$T/withgh" true)"
check 'the helper is gh auth git-credential' '!gh auth git-credential' "$(helpers)"
check 'second run: kept' 'gh credential helper: kept for github.com' "$(run "$T/withgh" true)"
check 'and not duplicated' 1 "$(helpers | wc -l | tr -d ' ')"

echo
echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
