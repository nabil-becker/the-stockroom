#!/usr/bin/env python3
"""Fail when register-engine's README or NOTES quote a version the code does not have.

The docs show what `register-engine version` prints ("register-engine 0.3.1 (format v2, sign-packet
0.7.0)") and an exact-version pin (`:0.3.1`). Both go stale when the engine or its vendored
sign-packet library is bumped, because nothing else ties them to the code. This compares them with
`__version__` in src/register-engine/registerengine/__init__.py and
src/register-engine/signpacket/__init__.py and reports file:line. The README's "Changes" section
(old versions on purpose) is skipped. Usage: check_doc_versions.py [ROOT]. Docker-free, stdlib only.
"""
import re
import sys
from pathlib import Path

FEATURE = "src/register-engine"
VERSION_LINE = re.compile(r"register-engine (\d+\.\d+\.\d+) \(format v\d+, sign-packet (\d+\.\d+\.\d+)\)")
PIN = re.compile(r"`:(\d+\.\d+\.\d+)`")
DECLARED = re.compile(r"""^__version__\s*=\s*["'](\d+\.\d+\.\d+)["']""", re.M)


def declared(path):
    if not path.is_file():
        return None
    match = DECLARED.search(path.read_text())
    return match.group(1) if match else None


def check(root):
    base = root / FEATURE
    engine = declared(base / "registerengine" / "__init__.py")
    library = declared(base / "signpacket" / "__init__.py")
    if engine is None or library is None:
        return [f"{FEATURE}: no __version__ in registerengine/__init__.py or signpacket/__init__.py"]
    findings = []
    for name in ("README.md", "NOTES.md"):
        doc = base / name
        if not doc.is_file():
            continue
        for number, line in enumerate(doc.read_text().splitlines(), 1):
            if name == "README.md" and line.startswith("## Changes"):
                break
            where = f"{FEATURE}/{name}:{number}"
            for shown_engine, shown_library in VERSION_LINE.findall(line):
                if shown_engine != engine:
                    findings.append(f"{where}: shows register-engine {shown_engine}, the code says {engine}")
                if shown_library != library:
                    findings.append(f"{where}: shows sign-packet {shown_library}, the vendored library says {library}")
            for pinned in PIN.findall(line):
                if pinned != engine:
                    findings.append(f"{where}: pins `:{pinned}`, the code says {engine}")
    return findings


def main(argv):
    root = Path(argv[1]) if len(argv) > 1 else Path(__file__).resolve().parents[2]
    findings = check(root)
    for finding in findings:
        print(finding, file=sys.stderr)
    if findings:
        print("Update the version examples in register-engine's NOTES.md and README.md (task docs).", file=sys.stderr)
        return 1
    print("register-engine docs: version examples match the code")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
