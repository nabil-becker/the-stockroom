#!/bin/sh
set -eu
dir="$(dirname "$0")/.."
grep -q '^name: liz-std-change-flow$' "$dir/SKILL.md"
grep -q '^allowed-tools: ' "$dir/SKILL.md"
grep -q '^\[skills/liz-std-change-flow\]$' "$dir/liz-std-change-flow.layer"
grep -q '^lock body$' "$dir/liz-std-change-flow.layer"
grep -q '^lock files$' "$dir/liz-std-change-flow.layer"
test -s "$dir/resources/checklist.md"
# Every file that names the policy's version names the same one.
policy=1.3.0
grep -Fq "\`policies/POL-CHANGE-FLOW\`, version $policy" "$dir/SKILL.md"
for file in resources/checklist.md; do
  if ! grep -Fq "POL-CHANGE-FLOW $policy" "$dir/$file"; then
    echo "$file does not cite POL-CHANGE-FLOW $policy" >&2
    exit 1
  fi
done
# CHG-FLOW-7 as of 1.1.0: waiting on the operator shows by Status.
for file in SKILL.md resources/checklist.md; do
  if ! grep -Fq "sub-issue's Status, not by a review request" "$dir/$file"; then
    echo "$file does not state CHG-FLOW-7 as of $policy" >&2
    exit 1
  fi
done
# CHG-FLOW-3 as of 1.2.0: how another repository promotes an issue or takes it over.
for file in SKILL.md resources/checklist.md; do
  if ! grep -Fq "promote one of its issues" "$dir/$file" || ! grep -Fq "take it over" "$dir/$file"; then
    echo "$file does not state CHG-FLOW-3 as of $policy" >&2
    exit 1
  fi
done
# CHG-FLOW-14 as of 1.3.0: no redact list (the operator's ruling, 2026-12-18, the-boardroom#108).
for file in SKILL.md resources/checklist.md; do
  if grep -Eiq "redact.list" "$dir/$file"; then
    echo "$file still names a redact list, dropped from CHG-FLOW-14 in $policy" >&2
    exit 1
  fi
done
# Every rule of the policy is carried into the skill and the checklist.
n=1
while [ "$n" -le 15 ]; do
  if ! grep -Eq "CHG-FLOW-$n([^0-9]|\$)" "$dir/SKILL.md"; then
    echo "CHG-FLOW-$n is not in SKILL.md" >&2
    exit 1
  fi
  if ! grep -Eq "CHG-FLOW-$n([^0-9]|\$)" "$dir/resources/checklist.md"; then
    echo "CHG-FLOW-$n is not in checklist.md" >&2
    exit 1
  fi
  n=$((n + 1))
done
