#!/bin/sh
set -eu
dir="$(dirname "$0")/.."
grep -q '^name: liz-view-change-flow$' "$dir/SKILL.md"
grep -q 'liz-std-change-flow' "$dir/SKILL.md"
grep -q '^\[skills/liz-view-change-flow\]$' "$dir/liz-view-change-flow.layer"
if grep -q '^lock ' "$dir/liz-view-change-flow.layer"; then
  echo "a view locks nothing" >&2
  exit 1
fi
# The default guide states what the primitive's items turn on.
guide="$dir/resources/CONTRIBUTING.md"
for phrase in 'Status' 'initiative' 'blocked by' 'In review' "sub-issue's Status" 'author:@me' 'one pull request' \
  'revert' 'deployed state' 'slow-lane' 'bypassed' 'replacement exists' 'never follow from a merge' \
  'secret' 'PHI' 'email address' 'ledger entry' 'hand-off' 'the-boardroom' \
  'promote one of this repository' 'take its work over' 'Source' 'link back' 'stays where it is'; do
  if ! grep -Fq "$phrase" "$guide"; then
    echo "the default guide does not say: $phrase" >&2
    exit 1
  fi
done
# liz-std-change-flow 1.1.0 (POL-CHANGE-FLOW 1.3.0, CHG-FLOW-14): no redact list.
for file in SKILL.md resources/CONTRIBUTING.md; do
  if grep -Eiq 'redact.list' "$dir/$file"; then
    echo "$file still names a redact list" >&2
    exit 1
  fi
done
# Waiting on the operator shows by Status (POL-CHANGE-FLOW 1.1.0), never by a review request.
if grep -Eiq 'review[- ]request' "$guide"; then
  echo "the default guide still uses review requests" >&2
  exit 1
fi
