---
name: flow-close-tally
description: "At session close, tallies how each answer form did, rolls it up, and suggests one change only on a real signal. Use when the operator is closing the session."
metadata:
  version: "0.1.0"
  tier: transition
  uses: "flow-tally-record"
---

# Close and tally

Tracking is offered, not enforced. Skip this if the operator turned it off. Workflow:
[references/close-tally.bpmn](references/close-tally.bpmn).

1. Add this session's lines, as `flow-tally-record` describes.
2. **Wait for enough.** Change nothing until there are 10 sessions since the last change.
3. **Roll up.** Every 10 sessions, add them into one summary and drop the raw lines. Keep the last 10 summaries.
4. **Change only on a real signal.** If a form missed more than 40% of the time in a summary, propose one small
   change to the values in the skill. On the operator's go, merge and publish it, then count again.
5. **Stop when settled.** After three summaries in a row under 40%, offer to stop tracking.

The numbers are starting values. Prefer the forms with the best record: that is the weighting for response types.
