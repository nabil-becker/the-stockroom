#!/usr/bin/env python3
"""Claude Code hook that keeps session-close information through compaction.

PreCompact: stdout becomes instructions for the compaction summary.
SessionStart (compact): stdout is added to the compacted context.
"""
import json
import os
import sys

LIMIT = 6000  # hook output is capped at 10,000 characters


def main():
    event = json.load(sys.stdin)
    config = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
    notes = os.path.join(config, "session-notes", f"{event['session_id']}.md")
    transcript = event.get("transcript_path", "unknown")
    name = event.get("hook_event_name")

    if name == "PreCompact":
        print(
            "Keep these for the session close, word for word, under a heading "
            "'Kept for session close': every message starting with 'stake', every "
            "correction the user made, and every failure, stall or workaround. "
            f"Also keep these two paths. Notes file: {notes} Transcript: {transcript}"
        )
    elif name == "SessionStart" and event.get("source") == "compact":
        print(
            "This session was compacted. Keep adding stake notes and friction to "
            f"{notes}. At session close, read that file and search the full "
            f"transcript at {transcript} for anything the summary dropped."
        )
        if os.path.isfile(notes):
            with open(notes, encoding="utf-8", errors="replace") as f:
                text = f.read()
            print("Notes so far:\n" + text[-LIMIT:])


if __name__ == "__main__":
    main()
