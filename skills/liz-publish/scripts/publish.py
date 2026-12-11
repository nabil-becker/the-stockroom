#!/usr/bin/env python3
"""Publish one HTML page, a zip bundle or a folder to the workshop's publish host.

The post carries the publish token from the PUBLISH_TOKEN environment variable, which the
workshop-secrets MCP injects from OpenBao (`secret/agent/publish#token`) so the agent never sees
it. The token is never printed, logged, written to a file, or passed to another program.

Usage: publish.py PATH [--id ID]

Prints the server's JSON (id, url, expires) on success. Exit codes: 0 published, 1 the server
refused or could not be reached, 2 the input or the token is not usable.
Python standard library only.
"""
import argparse
import io
import json
import os
import re
import sys
import urllib.error
import urllib.request
import zipfile
from pathlib import Path

DEFAULT_HOST = "publish.lab.thelizardslut.fans"
HOST_VARIABLE = "PUBLISH_HOST"
TOKEN_VARIABLE = "PUBLISH_TOKEN"
MAX_FILES = 2000
MAX_UNPACKED = 128 * 1024 * 1024
MAX_POSTED = 32 * 1024 * 1024
TIMEOUT = 120
HOST = re.compile(r"[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?(?::[0-9]{1,5})?\Z")
ARTIFACT_ID = re.compile(r"[A-Za-z0-9_-]{1,128}\Z")


class Problem(Exception):
    """A failure to report in plain words; `code` is the exit code."""

    def __init__(self, message, code=2):
        super().__init__(message)
        self.code = code


def publish_token(environ):
    token = environ.get(TOKEN_VARIABLE, "").strip()
    if not token:
        raise Problem(f"{TOKEN_VARIABLE} is not set. Run this through the workshop-secrets MCP "
                      "(run_with_secret, env {\"PUBLISH_TOKEN\": \"agent/publish#token\"}). "
                      "Nothing was posted.")
    return token


def zip_folder(folder):
    """The folder as a zip in memory: relative paths, no links, index.html at the root."""
    if not (folder / "index.html").is_file():
        raise Problem(f"{folder}: a folder needs index.html at its root.")
    files, skipped, total = [], 0, 0
    for directory, names, filenames in os.walk(folder, followlinks=False):
        here = Path(directory)
        for name in list(names):
            if (here / name).is_symlink():
                raise Problem(f"{here / name}: a bundle holds no links.")
            if name.startswith("."):
                names.remove(name)
                skipped += 1
        for name in filenames:
            path = here / name
            if path.is_symlink():
                raise Problem(f"{path}: a bundle holds no links.")
            if name.startswith("."):
                skipped += 1
                continue
            if not path.is_file():
                raise Problem(f"{path}: not a regular file.")
            total += path.stat().st_size
            files.append(path)
    if len(files) > MAX_FILES:
        raise Problem(f"{folder}: {len(files)} files; a bundle holds at most {MAX_FILES}.")
    if total > MAX_UNPACKED:
        raise Problem(f"{folder}: {total} bytes; a bundle holds at most {MAX_UNPACKED} unpacked.")
    if skipped:
        print(f"Left out {skipped} hidden file(s) or folder(s) (names that start with a dot).", file=sys.stderr)
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w", zipfile.ZIP_DEFLATED) as bundle:
        for path in sorted(files):
            bundle.write(path, path.relative_to(folder).as_posix())
    return buffer.getvalue()


def check_zip(path, body):
    try:
        with zipfile.ZipFile(io.BytesIO(body)) as bundle:
            names = bundle.namelist()
    except zipfile.BadZipFile:
        raise Problem(f"{path}: not a zip file.") from None
    if "index.html" not in names:
        raise Problem(f"{path}: a bundle needs index.html at its root.")
    for name in names:
        if name.startswith(("/", "\\")) or ".." in re.split(r"[/\\]", name) or re.match(r"[A-Za-z]:", name):
            raise Problem(f"{path}: {name!r} is not a relative path inside the bundle.")


def load(path):
    """(content type, body) for a .html file, a .zip file or a folder."""
    path = Path(path)
    if path.is_symlink():
        raise Problem(f"{path}: is a link; give the file or folder itself.")
    if path.is_dir():
        kind, body = "application/zip", zip_folder(path)
    elif path.is_file():
        suffix = path.suffix.lower()
        if suffix in (".html", ".htm"):
            kind = "text/html"
        elif suffix == ".zip":
            kind = "application/zip"
        else:
            raise Problem(f"{path}: give an .html file, a .zip bundle or a folder.")
        if path.stat().st_size > MAX_POSTED:
            raise Problem(f"{path}: larger than the {MAX_POSTED} bytes the publish host takes in one post.")
        body = path.read_bytes()
        if kind == "application/zip":
            check_zip(path, body)
    else:
        raise Problem(f"{path}: no such file or folder.")
    if not body:
        raise Problem(f"{path}: is empty.")
    if len(body) > MAX_POSTED:
        raise Problem(f"{path}: {len(body)} bytes as posted; the publish host takes at most {MAX_POSTED}.")
    return kind, body


def base_url(environ):
    host = environ.get(HOST_VARIABLE, "").strip() or DEFAULT_HOST
    if not HOST.match(host):
        raise Problem(f"{HOST_VARIABLE} must be a host name (with an optional port), not a URL.")
    return f"https://{host}"


class NoRedirect(urllib.request.HTTPRedirectHandler):
    """A redirect is never followed: the token goes to the publish host only."""

    def redirect_request(self, *args, **kwargs):
        return None


def send(url, kind, body, token):
    """POST the body; return (status, response body as text)."""
    request = urllib.request.Request(url, data=body, method="POST", headers={
        "Authorization": f"Bearer {token}", "Content-Type": kind, "Accept": "application/json"})
    opener = urllib.request.build_opener(NoRedirect)
    try:
        with opener.open(request, timeout=TIMEOUT) as response:
            return response.status, response.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as error:
        with error:
            return error.code, error.read().decode("utf-8", "replace")
    except (urllib.error.URLError, OSError) as error:
        reason = getattr(error, "reason", error)
        raise Problem(f"Could not reach {url.split('/api/')[0]}: {reason}. Nothing was posted.", 1) from None


HINTS = {
    401: "the publish host did not accept the token",
    404: "the id is unknown or has expired; post without --id for a new page",
    413: "too large",
    415: "wrong content type",
    422: "the bundle breaks the rule (index.html at the root, relative paths, no links)",
}


def publish(path, artifact_id, environ, post):
    if artifact_id is not None and not ARTIFACT_ID.match(artifact_id):
        raise Problem("--id must be the id an earlier post returned.")
    kind, body = load(path)
    url = base_url(environ) + "/api/artifacts/" + (artifact_id or "")
    token = publish_token(environ)
    status, text = post(url, kind, body, token)
    text = text.replace(token, "[token]")
    del token
    try:
        answer = json.loads(text)
    except ValueError:
        answer = None
    if status in (200, 201) and isinstance(answer, dict) and "url" in answer:
        return answer
    error = answer.get("error") if isinstance(answer, dict) else None
    if not error:
        error = HINTS.get(status) or (" ".join(text.split())[:300] or "no reason given")
    elif status in HINTS:
        error = f"{error} ({HINTS[status]})"
    if 300 <= status < 400:
        error = "the publish host answered with a redirect, which is not followed (most likely to the SSO sign-in: the post path should skip it)"
    raise Problem(f"Refused: HTTP {status}: {error}", 1)


def main(argv=None, environ=None, post=send):
    parser = argparse.ArgumentParser(
        description="Publish an HTML page, a zip bundle or a folder to the workshop's publish host.",
        epilog=f"The host is {HOST_VARIABLE} (default {DEFAULT_HOST}); the token is {TOKEN_VARIABLE}.")
    parser.add_argument("path", help="an .html file, a .zip bundle, or a folder with index.html at its root")
    parser.add_argument("--id", dest="artifact_id", help="replace the page an earlier post returned this id for")
    arguments = parser.parse_args(argv)
    try:
        answer = publish(arguments.path, arguments.artifact_id, os.environ if environ is None else environ, post)
    except Problem as problem:
        print(problem, file=sys.stderr)
        return problem.code
    print(json.dumps(answer))
    return 0


if __name__ == "__main__":
    sys.exit(main())
