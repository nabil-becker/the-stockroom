"""The register-engine command (README.md, "Tasks"): what is installed, what is ready, the types the
capability Features gave, a check of one store, its change feed and its SQLite index. It writes only
through an ingest route (the drop folder, the socket); the capability Features have the other commands that write."""
from __future__ import annotations

import argparse
import json
import os
import shutil
import signal
import socket
import stat
import struct
import sys
import threading
import time
from pathlib import Path

from . import __version__, adapters, core
from . import registertypes as types

LIB = Path(__file__).resolve().parents[1]


def _emit(a, value, text: str) -> None:
    print(json.dumps(value, indent=2, sort_keys=True, default=str) if getattr(a, "json", False) else text)


def cmd_version(a) -> int:
    v = {"register-engine": __version__, "format": core.VERSION, "sign-packet": core.sp.__version__,
         "python": sys.version.split()[0], "library": str(LIB), "types": str(types.TYPES_DIR)}
    _emit(a, v, f"register-engine {__version__} (format v{core.VERSION}, sign-packet {core.sp.__version__})\n"
                f"python : {v['python']}\nlibrary: {v['library']}\ntypes  : {v['types']}")
    return 0


def cmd_check(a) -> int:
    try:
        n = len(types.load())
        tok, tdetail = True, f"{n} type(s) from {types.TYPES_DIR}"
    except types.TypesError as e:
        tok, tdetail = False, str(e)
    parts = [("python", sys.version_info >= (3, 11), sys.version.split()[0]),
             ("ssh-keygen", shutil.which("ssh-keygen") is not None, shutil.which("ssh-keygen") or "missing"),
             ("sign-packet", tuple(int(x) for x in core.sp.__version__.split(".")[:3]) >= core.SIGN_PACKET_MIN,
              core.sp.__version__),
             ("types", tok, tdetail)]
    _emit(a, [{"part": p, "ready": ok, "detail": d} for p, ok, d in parts],
          "\n".join(f"register-engine: {p:<11} {'ready' if ok else 'NOT READY'}  {d}" for p, ok, d in parts))
    return 0 if all(ok for _, ok, _ in parts) else 1


def cmd_setup(a) -> int:
    """Nothing to prepare: the engine keeps no state of its own; each capability Feature keeps its own."""
    print("register-engine: nothing to set up (each capability Feature keeps its own state)")
    return 0


def cmd_types(a) -> int:
    try:
        ts = types.load()
    except types.TypesError as e:
        raise SystemExit(f"register-engine: {e}")
    rows = [{"name": t.name, "feature": t.feature, "kinds": sorted(t.kinds), "description": t.description,
             "outside_git": t.outside_git} for t in sorted(ts.values(), key=lambda t: t.name)]
    _emit(a, rows, "\n".join(f"register-engine: {r['name']:<10} from {r['feature']:<22} {r['description']}" for r in rows))
    return 0


def _read(a):
    """Read the store of `a` as one register of its type: (type, ledger), with the type's own flags."""
    try:
        t = types.get(a.type)
    except (types.TypesError, ValueError) as e:
        raise SystemExit(f"register-engine: {e}")
    store = Path(a.store)
    if not store.is_dir():
        raise SystemExit(f"register-engine: no store folder {store}")
    anchors = adapters.load_anchors(Path(a.anchors)) if a.anchors else {}
    led = core.read(adapters.raws(adapters.DirStore(store)), anchors, None, a.register, t.kinds, a.format)
    if t.project is not None:
        _, more = t.project(led)
        for i, fs in more.items():
            led.flags.setdefault(i, []).extend(f for f in fs if f not in led.flags.get(i, []))
    return t, led


def cmd_verify(a) -> int:
    """Read one store as one register: every entry checked (format, register, kind, signature,
    roster, anchors); exit 1 on a refusal, a held entry or a fork no operator ruled on."""
    t, led = _read(a)
    r = {"register": a.register, "type": t.name, "format": a.format, "valid": len(led.valid), "held": led.held,
         "refused": {i: list(c) for i, c in led.refused.items()}, "unruled_forks": led.unruled_forks,
         "pruned": sorted(led.pruned), "flags": led.flags}
    bad = bool(led.refused or led.held or led.unruled_forks)
    _emit(a, r, f"register-engine: {a.register} ({t.name}): {len(led.valid)} valid, {len(led.held)} held, "
                f"{len(led.refused)} refused, {len(led.unruled_forks)} unruled fork(s)"
                + "".join(f"\n  refused {i[:16]}: {c[0]} {c[1]}" for i, c in led.refused.items()))
    return 1 if bad else 0


def cmd_index(a) -> int:
    """Rebuild the SQLite index of one store (SPEC.md, "Sources, sinks and stores": a view, never the
    source of truth): entries, parents, heads, flags, forks, held and refused, plus the type's own tables."""
    t, led = _read(a)
    adapters.write_sqlite(led, Path(a.db), t.views or None, t.index)
    _emit(a, {"db": str(a.db), "register": a.register, "type": t.name, "entries": len(led.valid),
              "held": len(led.held), "refused": len(led.refused)},
          f"register-engine: {a.db}: {len(led.valid)} entries indexed ({len(led.held)} held, {len(led.refused)} refused)")
    return 0


def cmd_watch(a) -> int:
    """The change feed (SPEC.md, "The change feed"): the valid entries new since a cursor as JSON lines,
    then {"cursor": ...}. With --follow, keep checking the store and print what arrives; stop with Ctrl-C."""
    cursor = [c for c in a.since.split(",") if c]
    if not all(core.ID_RE.fullmatch(c) for c in cursor):
        raise SystemExit("register-engine: --since takes entry ids (64 hex characters), comma-separated")
    if a.interval <= 0:
        raise SystemExit("register-engine: --interval must be above 0")
    first = True
    while True:
        _, led = _read(a)
        new = adapters.since(led, cursor)
        for i in new:
            print(json.dumps(adapters.feed_line(led, i, a.register), sort_keys=True), flush=True)
        if first or new:      # following, a cursor follows each batch, not each idle check
            print(json.dumps({"cursor": ",".join(led.heads)}), flush=True)
        first = False
        cursor = list(led.heads)
        if not a.follow:
            return 0
        try:
            time.sleep(a.interval)
        except KeyboardInterrupt:
            return 0


def _sign_body(a, t, anchors, key: Path, body) -> dict:
    """The check-and-sign path both routes share: `body` is {"kind": ..., "data": {...}}. Checked and
    signed as the entry of the key's chain, with `route` set in its data, then stored."""
    if not isinstance(body, dict) or not isinstance(body.get("kind"), str) \
            or not isinstance(body.get("data"), dict):
        raise core.Refused("bad-field", 'expected {"kind": "<kind>", "data": {...}}')
    data = dict(body["data"])
    if data.setdefault("route", a.route) != a.route:
        raise core.Refused("bad-field", "an entry cannot name another route")
    i = adapters.add(adapters.DirStore(Path(a.store)), key, a.principal, body["kind"], data, anchors,
                     register=a.register, kinds=t.kinds, fmt=a.format)
    return {"id": i, "kind": body["kind"]}


def _pick_up(a, t, anchors, key: Path, path: Path) -> dict:
    """One dropped file: a JSON object {"kind": ..., "data": {...}}. The caller removes the file."""
    if path.stat().st_size > core.MAX_BODY:
        raise core.Refused("bad-field", f"larger than {core.MAX_BODY} bytes")
    try:
        body = json.loads(path.read_text(encoding="utf-8"))
    except (ValueError, UnicodeError):
        raise core.Refused("bad-field", "not JSON") from None
    if not isinstance(body, dict) or set(body) != {"kind", "data"}:
        raise core.Refused("bad-field", 'expected {"kind": "<kind>", "data": {...}}')
    return _sign_body(a, t, anchors, key, body)


def _reject(path: Path, rejects: Path, e: core.Refused) -> Path:
    rejects.mkdir(parents=True, exist_ok=True)
    dest, n = rejects / path.name, 0
    while dest.exists() or dest.with_name(dest.name + ".why").exists():
        n += 1
        dest = rejects / f"{path.name}.{n}"
    path.replace(dest)
    dest.with_name(dest.name + ".why").write_text(f"{e.code}: {e.detail}\n", encoding="utf-8")
    return dest


def cmd_ingest_drop(a) -> int:
    """The drop-folder route (SPEC.md, "Ingest routes"): each `*.json` file dropped in the folder is
    checked against the register's type, signed with the route's key, recorded with its route, stored,
    and then removed. A file the checks refuse is moved to the rejects folder with a `.why` file.
    Exit 1 when a file was rejected or could not be stored."""
    try:
        t = types.get(a.type)
    except (types.TypesError, ValueError) as e:
        raise SystemExit(f"register-engine: {e}")
    drop, key = Path(a.drop), Path(a.key)
    for what, p in (("drop folder", drop), ("store folder", Path(a.store))):
        if not p.is_dir():
            raise SystemExit(f"register-engine: no {what} {p}")
    if not key.is_file():
        raise SystemExit(f"register-engine: no private key {key}")
    if a.interval <= 0:
        raise SystemExit("register-engine: --interval must be above 0")
    rejects = Path(a.rejects) if a.rejects else drop / "rejected"
    anchors = adapters.load_anchors(Path(a.anchors)) if a.anchors else {}
    bad = False
    while True:
        for path in sorted(drop.glob("*.json")):
            if path.is_symlink() or not path.is_file():
                continue
            out: dict = {"file": path.name}
            try:
                out.update(_pick_up(a, t, anchors, key, path), result="stored")
                path.unlink()       # only after the store has it: a crash in between stores it again, never loses it
            except core.Refused as e:
                if e.code == "bad-chain":      # the key's own chain forked: not this file's fault, so it stays
                    out.update(result="held", code=e.code, detail=e.detail)
                else:
                    out.update(result="rejected", code=e.code, detail=e.detail, moved=str(_reject(path, rejects, e)))
                bad = True
            except OSError as e:
                out.update(result="held", code="io", detail=str(e))
                bad = True
            print(json.dumps(out, sort_keys=True), flush=True)
        if not a.follow:
            return 1 if bad else 0
        try:
            time.sleep(a.interval)
        except KeyboardInterrupt:
            return 1 if bad else 0


STOP = threading.Event()    # set by SIGINT/SIGTERM (and by a test) to end `ingest socket`


def _read_line(conn: socket.socket) -> bytes:
    """One request: bytes up to the first newline (or EOF), at most the body limit plus the envelope."""
    buf, limit = b"", core.MAX_BODY + 1024
    while b"\n" not in buf:
        chunk = conn.recv(65536)
        if not chunk:
            break
        buf += chunk
        if len(buf) > limit:
            raise core.Refused("bad-field", f"larger than {core.MAX_BODY} bytes")
    return buf.split(b"\n", 1)[0]


def _serve_one(a, t, anchors, key: Path, conn: socket.socket) -> dict:
    """One connection, one request, one reply line. The reply says `ok` and the entry's `id`, or
    `ok: false` with the refusal's `code` and `detail`; nothing is stored unless it says ok."""
    try:
        _, uid, _ = struct.unpack("3i", conn.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, struct.calcsize("3i")))
        if uid != os.geteuid():
            return {"ok": False, "code": "forbidden", "detail": "only the user running the engine may connect"}
        conn.settimeout(10)
        try:
            body = json.loads(_read_line(conn).decode("utf-8"))
        except (ValueError, UnicodeError):
            raise core.Refused("bad-field", "not JSON") from None
        if not isinstance(body, dict) or body.get("verb") != "add" or set(body) != {"verb", "kind", "data"}:
            raise core.Refused("bad-field", 'expected {"verb": "add", "kind": "<kind>", "data": {...}}; add is the only verb')
        return {"ok": True, **_sign_body(a, t, anchors, key, {"kind": body["kind"], "data": body["data"]})}
    except core.Refused as e:
        return {"ok": False, "code": e.code, "detail": e.detail}
    except (OSError, ValueError) as e:      # the disk, a slow client, a failed signature: nothing was stored
        return {"ok": False, "code": "io", "detail": str(e) or type(e).__name__}


def _claim_socket(path: Path) -> socket.socket:
    """Bind the socket at `path`, mode 0600, removing a stale file left by a dead engine but never one
    that something still listens on, and never anything that is not a socket."""
    if len(os.fsencode(path)) > 100:
        raise SystemExit(f"register-engine: the socket path is too long for a Unix socket: {path}")
    if not path.parent.is_dir():
        raise SystemExit(f"register-engine: no folder {path.parent} for the socket")
    if path.is_symlink() or (path.exists() and not stat.S_ISSOCK(path.lstat().st_mode)):
        raise SystemExit(f"register-engine: {path} exists and is not a socket")
    if path.exists():
        probe = socket.socket(socket.AF_UNIX)
        try:
            probe.connect(str(path))
        except OSError:
            path.unlink()
        else:
            raise SystemExit(f"register-engine: something is already listening on {path}")
        finally:
            probe.close()
    srv = socket.socket(socket.AF_UNIX)
    old = os.umask(0o177)       # never visible with a wider mode, not even for a moment
    try:
        srv.bind(str(path))
    finally:
        os.umask(old)
    os.chmod(path, 0o600)
    srv.listen(8)
    return srv


def cmd_ingest_socket(a) -> int:
    """The socket route (SPEC.md, "Ingest routes"): a Unix socket, mode 0600, that takes one verb,
    `add`, from the user who runs the engine. Each request goes through the same check-and-sign path
    as the drop folder, with the route recorded as `data.route` (default `socket`). Runs until SIGINT or
    SIGTERM, then removes the socket and exits 0. Each request is one JSON line on stdout."""
    try:
        t = types.get(a.type)
    except (types.TypesError, ValueError) as e:
        raise SystemExit(f"register-engine: {e}")
    key = Path(a.key)
    if not Path(a.store).is_dir():
        raise SystemExit(f"register-engine: no store folder {a.store}")
    if not key.is_file():
        raise SystemExit(f"register-engine: no private key {key}")
    anchors = adapters.load_anchors(Path(a.anchors)) if a.anchors else {}
    path = Path(a.socket)
    srv = _claim_socket(path)
    srv.settimeout(0.5)
    STOP.clear()
    if threading.current_thread() is threading.main_thread():
        for sig in (signal.SIGINT, signal.SIGTERM):
            signal.signal(sig, lambda *_: STOP.set())
    print(json.dumps({"listening": str(path)}, sort_keys=True), flush=True)
    try:
        while not STOP.is_set():
            try:
                conn, _ = srv.accept()
            except socket.timeout:
                continue
            with conn:
                out = _serve_one(a, t, anchors, key, conn)
                try:
                    conn.sendall((json.dumps(out, sort_keys=True) + "\n").encode())
                except OSError:
                    pass        # the caller left; if it was stored, the entry stands
                print(json.dumps(out, sort_keys=True), flush=True)
    finally:
        srv.close()
        path.unlink(missing_ok=True)
    return 0


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(prog="register-engine", description=__doc__)
    sub = ap.add_subparsers(dest="cmd", required=True)

    def command(name, fn, help_):
        c = sub.add_parser(name, help=help_)
        c.add_argument("--json", action="store_true", help="output for machines")
        c.set_defaults(fn=fn)
        return c

    command("version", cmd_version, "what is installed")
    command("check", cmd_check, "what is ready; non-zero when not")
    command("setup", cmd_setup, "nothing to prepare (idempotent, never fatal)")
    command("types", cmd_types, "the register types installed, and which Feature gave each")

    def store_args(c):
        c.add_argument("store", help="the store folder (one <id>.entry file per entry)")
        c.add_argument("--register", required=True, help="the register's name: every entry must name it")
        c.add_argument("--type", default="log", help="its type (default: log)")
        c.add_argument("--anchors", help="the anchors file (operator keys this reader trusts)")
        c.add_argument("--format", type=int, choices=core.FORMATS, default=2,
                       help="the register's format: 2 (a roster) or 3 (identity and permission); default 2")

    store_args(command("verify", cmd_verify, "check every entry of one store as one register"))
    c = command("index", cmd_index, "rebuild the SQLite index of one store (a view: rebuilt each time)")
    store_args(c)
    c.add_argument("--db", required=True, help="the index file to write (replaced whole, never half-written)")
    ingest = sub.add_parser("ingest", help="put entries into a store through a route (drop folder, socket)")
    routes = ingest.add_subparsers(dest="route_name", required=True)
    c = routes.add_parser("drop", help="sign and store each JSON file dropped in a folder; reject what the checks refuse")
    c.add_argument("--json", action="store_true", help=argparse.SUPPRESS)   # its output is always JSON lines
    c.set_defaults(fn=cmd_ingest_drop)
    c.add_argument("drop", help="the folder watched for *.json files (write elsewhere, then rename into it)")
    store_args(c)
    c.add_argument("--key", required=True, help="the private key (OpenSSH Ed25519) that signs on pickup")
    c.add_argument("--principal", required=True, help="the name the entries are signed as")
    c.add_argument("--route", default="drop", help="the route recorded as data.route on each entry (default: drop)")
    c.add_argument("--rejects", help="where refused files go (default: <drop folder>/rejected)")
    c.add_argument("--follow", action="store_true", help="keep watching the folder until Ctrl-C")
    c.add_argument("--interval", type=float, default=2.0, help="seconds between looks with --follow (default 2)")
    c = routes.add_parser("socket", help="sign and store each entry a local caller sends over a Unix socket (mode 0600)")
    c.add_argument("--json", action="store_true", help=argparse.SUPPRESS)   # its output is always JSON lines
    c.set_defaults(fn=cmd_ingest_socket)
    c.add_argument("socket", help="the socket file to create (its folder must exist; removed on exit)")
    store_args(c)
    c.add_argument("--key", required=True, help="the private key (OpenSSH Ed25519) that signs each entry")
    c.add_argument("--principal", required=True, help="the name the entries are signed as")
    c.add_argument("--route", default="socket", help="the route recorded as data.route on each entry (default: socket)")
    c = command("watch", cmd_watch, "print the entries new since a cursor as JSON lines, then the next cursor")
    store_args(c)
    c.add_argument("--since", default="", help="the cursor a previous watch printed (default: everything)")
    c.add_argument("--follow", action="store_true", help="keep checking the store and print entries as they arrive")
    c.add_argument("--interval", type=float, default=2.0, help="seconds between checks with --follow (default 2)")
    a = ap.parse_args(argv)
    try:
        return a.fn(a)
    except ValueError as e:
        print(f"register-engine: {e}", file=sys.stderr)
        return 1
