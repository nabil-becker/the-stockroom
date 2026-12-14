"""The `spigot` register type, given by the spigot Feature (its NOTES, "The entry").

A spigot entry is what an agent says at the end of a unit of work, as text and ids only. It is a
`log` register with one kind, so a store of entries reads like any other register.

Kind:
    entry   {asked, out, evidence, friction, resources, route?}
        asked      what was asked for, in the asker's terms (an issue id, a one-line request)
        out        what came out: what was made or changed, with its ids (PR, commit, file)
        evidence   how a reader can check it: the ids and commands, never their secrets
        friction   what got in the way of the work, or "none"
        resources  what the work cost, in dollars at list price, or "not measured" and why
        route      how the entry arrived, set by the engine: "drop" (the drop folder) or "socket" (later)

Every field but `route` is required, a non-empty text of at most MAX_TEXT characters. An unknown
field is refused. A text that looks like a credential or an email address is refused, naming the
field and what it looked like (never the text): entries are stored in the clear and merged to other
stores. The guard catches the common shapes; it is not a promise that nothing slips by, so the writer
must still leave secrets out.

This module is self-contained (it imports only the engine), so it loads into the register-engine
Feature's types folder.
"""
from __future__ import annotations

import re

from registerengine import core
from registerengine.registertypes import RegisterType

TEXT_FIELDS = ("asked", "out", "evidence", "friction", "resources")
ROUTES = ("drop", "socket")
MAX_TEXT = 8000

# (what it looks like, pattern). Each is a shape of a credential or an address, not a word list.
GUARD = (
    ("a password in a URL", re.compile(r"[a-z][a-z0-9+.-]*://[^/\s:@]+:[^/\s@]+@")),
    ("an email address", re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}")),
    ("a private key", re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY")),
    ("a public key line", re.compile(r"\b(?:ssh-(?:ed25519|rsa)|ecdsa-sha2-nistp\d+) AAAA[0-9A-Za-z+/]{20,}")),
    ("a GitHub token", re.compile(r"\b(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,})")),
    ("a cloud access key", re.compile(r"\b(?:AKIA|ASIA)[0-9A-Z]{16}\b")),
    ("a chat or API token", re.compile(r"\b(?:xox[abprs]-[A-Za-z0-9-]{10,}|sk-[A-Za-z0-9_-]{20,}|hvs\.[A-Za-z0-9_-]{20,})")),
    ("a JSON web token", re.compile(r"\beyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}")),
    ("a bearer token", re.compile(r"(?i)\bbearer\s+[A-Za-z0-9._~+/=-]{20,}")),
    ("a secret assigned a value",
     re.compile(r"(?i)\b(?:pass(?:word|wd)?|secret|token|api[_-]?key|access[_-]?key|private[_-]?key)\b\s*[:=]\s*[\"']?[^\s\"',;]{6,}")),
)


def _need(ok, what: str) -> None:
    if not ok:
        raise core.Refused("bad-field", what)


def _entry(d: dict) -> None:
    _need(set(TEXT_FIELDS) <= set(d) <= {*TEXT_FIELDS, "route"}, "entry: asked, out, evidence, friction, resources, and route only")
    for f in TEXT_FIELDS:
        v = d[f]
        _need(isinstance(v, str) and v.strip() != "", f"entry.{f}: a non-empty text")
        _need(len(v) <= MAX_TEXT, f"entry.{f}: at most {MAX_TEXT} characters")
        for what, rx in GUARD:
            _need(not rx.search(v), f"entry.{f}: looks like {what}; entries hold text and ids only, never secrets or addresses")
    _need("route" not in d or d["route"] in ROUTES, f"entry.route: one of {', '.join(ROUTES)}")


KINDS = {"entry": _entry}

TYPES = [RegisterType("spigot", KINDS, description="what an agent says at the end of a unit of work: asked, out, evidence, friction, resources (text and ids only)",
                      feature="spigot")]
