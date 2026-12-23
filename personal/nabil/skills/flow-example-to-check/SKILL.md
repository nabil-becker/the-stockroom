---
name: flow-example-to-check
description: "Turns one example of done into a check that runs and fails: ask, write, see it fail. Use when setting a target or fixing a bug."
metadata:
  version: "0.1.0"
  tier: transition
  uses: "flow-regression-test"
---

# Example to check

Workflow: [references/example-to-check.bpmn](references/example-to-check.bpmn).

1. Ask for an example of done, or take it from the request.
2. Write it as a check, following `flow-regression-test`.
3. Run it and see it fail for the expected reason.

If it cannot be written as a check, say so: the target is not clear yet.

Measure: examples that could not be checked.
