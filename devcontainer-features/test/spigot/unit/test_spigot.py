#!/usr/bin/env python3
"""The spigot Feature (src/spigot): the `spigot` register type, and install.sh.

    the type       a valid entry; a missing, empty, unknown, mistyped or oversized field; the route
                   (drop and socket allowed, another refused); text that looks like a credential or an
                   email address refused, with the field named and the text never repeated, and the
                   ids an entry is made of (commit, PR, path, URL) let through
    the engine     the module loads from a types folder; a file dropped through `ingest drop` is
                   stored with its route recorded, a bad one is rejected with the reason
    install.sh     into a throwaway root with DESTDIR: the type, the Taskfile, the option

Keys and stores are made fresh in a throwaway folder.
"""
import contextlib
import io
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
SRC = HERE.parents[2] / "src"
sys.path[:0] = [str(SRC / "register-engine"), str(SRC / "sign-packet")]
from registerengine import adapters, cli, core  # noqa: E402
from registerengine import registertypes as types  # noqa: E402

FAILED: list[str] = []
PASSED = 0
REG = "spigot-test"
GOOD = {"asked": "issue 12: add the type", "out": "PR 34, commit 3e02c28, src/spigot/types.d/spigot.py",
        "evidence": "task test:spigot-unit passes; https://github.com/o/r/pull/34", "friction": "none",
        "resources": "not measured: no meter in this session"}


def check(desc: str, ok: bool, got=None) -> None:
    global PASSED
    if ok:
        PASSED += 1
    else:
        FAILED.append(desc)
        print(f"FAIL: {desc}" + (f"\n  got: {got!r}"[:700] if got is not None else ""))


def refusal(kinds: dict, data: dict) -> str | None:
    try:
        kinds["entry"](data)
    except core.Refused as e:
        assert e.code == "bad-field", e.code
        return str(e)
    return None


def with_(**over) -> dict:
    d = {**GOOD, **over}
    return {k: v for k, v in d.items() if v is not ...}


def the_type(tmp: Path) -> dict:
    folder = tmp / "types.d"
    folder.mkdir(mode=0o755)
    module = folder / "spigot.py"
    module.write_text((SRC / "spigot/types.d/spigot.py").read_text())
    os.chmod(module, 0o644)
    ts = types.load(folder)
    check("type: the module loads, as spigot, given by the spigot Feature, with the one kind entry",
          "spigot" in ts and ts["spigot"].feature == "spigot" and list(ts["spigot"].kinds) == ["entry"], sorted(ts))
    kinds = ts["spigot"].kinds
    check("type: a valid entry passes, with and without route",
          refusal(kinds, GOOD) is None and refusal(kinds, with_(route="drop")) is None
          and refusal(kinds, with_(route="socket")) is None)
    check("type: a route that is neither drop nor socket is refused", "route" in (refusal(kinds, with_(route="email")) or ""))
    for f in GOOD:
        why = refusal(kinds, with_(**{f: ...}))
        check(f"type: a missing {f} is refused", why is not None and "asked, out" in why, why)
    check("type: an empty or blank field is refused, naming it", "entry.out" in (refusal(kinds, with_(out="  ")) or ""))
    check("type: a field that is not text is refused", "entry.asked" in (refusal(kinds, with_(asked=["a"])) or ""))
    check("type: an unknown field is refused", refusal(kinds, with_(secret_note="x")) is not None)
    check("type: an oversized field is refused", "at most" in (refusal(kinds, with_(evidence="x" * 8001)) or ""))

    looks_like = {
        "an email address": "mail me at someone@example.org",
        "a private key": "-----BEGIN OPENSSH PRIVATE KEY-----",
        "a GitHub token": "used ghp_" + "a1B2" * 9,
        "a cloud access key": "AKIA" + "ABCD" * 4,
        "a JSON web token": "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3.c2lnbmF0dXJlMTIzNDU2",
        "a bearer token": "Authorization: Bearer " + "abcdef0123456789" * 2,
        "a password in a URL": "cloned https://user:hunter2@host.example/repo",
        "a secret assigned a value": "set password=Sup3rS3cret in the file",
    }
    for what, text in looks_like.items():
        why = refusal(kinds, with_(friction=text))
        check(f"guard: {what} is refused, naming the field and the shape", why is not None and "entry.friction" in why and what in why, why)
        check(f"guard: the refusal for {what} does not repeat the text", why is not None and text not in why, why)
    check("guard: ids pass (a commit, a PR, a path, a URL, a hex digest, a token that is only named)",
          refusal(kinds, with_(evidence="3e02c28fa1, PR 34, https://github.com/o/r/pull/34, sha256 " + "ab" * 32
                               + ", the token expired, password rotation")) is None)
    return kinds


def through_the_drop_folder(tmp: Path, kinds: dict) -> None:
    op, agent = tmp / "keys" / "op", tmp / "keys" / "agent"
    (tmp / "keys").mkdir()
    pubs = {}
    for k in (op, agent):
        subprocess.run(["ssh-keygen", "-q", "-t", "ed25519", "-N", "", "-C", "", "-f", str(k)], check=True)
        pubs[k] = core.public_key(k)
    anchors_file = tmp / "anchors"
    anchors_file.write_text(f"operator-1 {pubs[op]}\n")
    store = tmp / "store"
    adapters.add(adapters.DirStore(store), op, "operator-1", "roster",
                 {"add": [{"key": pubs[agent], "as": "scribe", "role": "agent"}]}, adapters.load_anchors(anchors_file),
                 register=REG, kinds=kinds)
    drop = tmp / "drop"
    drop.mkdir()
    (drop / "good.json").write_text(json.dumps({"kind": "entry", "data": GOOD}))
    (drop / "leaky.json").write_text(json.dumps({"kind": "entry", "data": {**GOOD, "out": "mailed someone@example.org"}}))
    (drop / "short.json").write_text(json.dumps({"kind": "entry", "data": {"asked": "x"}}))
    out = io.StringIO()
    real = types.load
    types.load = lambda folder=None: real(tmp / "types.d" if folder is None else folder)
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
        code = cli.main(["ingest", "drop", str(drop), str(store), "--register", REG, "--type", "spigot", "--anchors", str(anchors_file),
                         "--key", str(agent), "--principal", "scribe"])
    types.load = real
    results = {r["file"]: r for r in map(json.loads, out.getvalue().splitlines())}
    led = core.read(adapters.raws(adapters.DirStore(store)), adapters.load_anchors(anchors_file), None, REG, kinds)
    stored = led.valid.get(results.get("good.json", {}).get("id"))
    check("drop: a good entry is stored with data.route recorded as drop, and the file is removed",
          stored is not None and stored.data == {**GOOD, "route": "drop"} and not (drop / "good.json").exists(), out.getvalue())
    check("drop: an entry that looks like an address, and one missing fields, are rejected with the reason, exit 1",
          code == 1 and "entry.out" in (drop / "rejected" / "leaky.json.why").read_text()
          and "bad-field" in (drop / "rejected" / "short.json.why").read_text(), out.getvalue())


def install(tmp: Path) -> None:
    def run(root: Path, **options) -> subprocess.CompletedProcess:
        return subprocess.run(["bash", str(SRC / "spigot/install.sh")], capture_output=True, text=True,
                              env={**os.environ, "DESTDIR": str(root), **options})
    root = tmp / "root-a"
    r = run(root)
    module = root / "usr/local/lib/register-engine/types.d/spigot.py"
    check("install: the type lands in register-engine's types folder, even when that is not installed yet, and again on a rerun",
          r.returncode == 0 and module.is_file() and (module.stat().st_mode & 0o777) == 0o644 and run(root).returncode == 0, r.stderr)
    check("install: the Taskfile is installed", (root / "usr/local/share/go-task/includes.d/spigot.yml").is_file())
    root = tmp / "root-b"
    r = run(root, INSTALLTASKFILE="false")
    check("install: installTaskfile=false installs no Taskfile, the type still", r.returncode == 0
          and not (root / "usr/local/share/go-task/includes.d/spigot.yml").exists()
          and (root / "usr/local/lib/register-engine/types.d/spigot.py").is_file(), r.stderr)


def main() -> int:
    with tempfile.TemporaryDirectory() as t:
        tmp = Path(t)
        os.chmod(tmp, 0o755)
        kinds = the_type(tmp)
        through_the_drop_folder(tmp, kinds)
        install(tmp)
    print(f"spigot: {PASSED} passed, {len(FAILED)} failed")
    return 1 if FAILED else 0


if __name__ == "__main__":
    sys.exit(main())
