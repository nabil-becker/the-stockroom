#!/usr/bin/env python3
"""Install session-notes.py into the user's Claude Code settings. Safe to run again."""
import json
import os
import shutil

config = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
os.makedirs(os.path.join(config, "hooks"), exist_ok=True)
shutil.copy(
    os.path.join(os.path.dirname(os.path.abspath(__file__)), "session-notes.py"),
    os.path.join(config, "hooks", "session-notes.py"),
)

path = os.path.join(config, "settings.json")
settings = {}
if os.path.isfile(path):
    with open(path, encoding="utf-8") as f:
        settings = json.load(f)

# "|| exit 0": exit code 2 from a PreCompact hook would block compaction.
command = f'python3 "{config}/hooks/session-notes.py" || exit 0'
for event, matcher in (("PreCompact", "manual|auto"), ("SessionStart", "compact")):
    groups = settings.setdefault("hooks", {}).setdefault(event, [])
    if not any(h.get("command") == command for g in groups for h in g.get("hooks", [])):
        groups.append({"matcher": matcher, "hooks": [{"type": "command", "command": command}]})

with open(path, "w", encoding="utf-8") as f:
    json.dump(settings, f, indent=2)
    f.write("\n")
print("installed in", path)
