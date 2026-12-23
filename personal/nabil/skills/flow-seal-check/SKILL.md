---
name: flow-seal-check
description: "Checks that what the work relies on is documented, at a high enough level and certified, and asks before going on if it is not. Use before building on something."
metadata:
  version: "0.1.0"
  tier: transition
  uses: "flow-seal-record flow-low-impact"
---

# Seal check

The flow is only valid on ground the practice understands. Workflow:
[references/seal-check.bpmn](references/seal-check.bpmn).

1. Find the record, as `flow-seal-record` describes.
2. Check three things: documented, at a high enough level, certified.
3. If all hold, go on.
4. If not, say what is missing, which level was asked for and when it was set, and ask
   **"do you still want me to?"** A plain yes carries on. Never refuse flatly.
5. Note the yes, so the level gets looked at.

Ask once per target, together with the go where there is one. `flow-low-impact` says when there is none.
