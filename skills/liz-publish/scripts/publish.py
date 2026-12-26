#!/usr/bin/env python3
"""Publish one HTML page, a zip bundle or a folder to the workshop's publish host.

The post carries the publish token from the PUBLISH_TOKEN environment variable, which the
workshop-secrets MCP injects from OpenBao (`secret/agent/publish#token`) so the agent never sees
it. The token is never printed, logged, written to a file, or passed to another program.

Usage: publish.py PATH [--id ID | --group HEAD_ID] [--ttl SECONDS|-1] [--title TITLE] [--tags a,b] [--summary S] [--author A]
                  [--source S] [--public --confirm-public]
       publish.py --list [--public]
       publish.py --delete ID [--public]

--ttl sets how long the page lives, in seconds (at most 30 days); -1 keeps it until it is deleted.
Without it a new page gets the host's default (12 hours, public 2 hours) and a replacement keeps its own.
--list prints the pages on the instance; --delete removes one page (and a group's subpages).

--group HEAD_ID posts a new page as a subpage of the page with that id (sent as X-Artifact-Group).
A group shares one lifetime: a post to any member renews them all. The host names a page's group
only on its first post, so --group never goes with --id; replace a subpage with its own --id.

--public posts to the public-ready instance instead (no login to view, on the internet), with the
token from PUBLISH_PUBLIC_TOKEN (`secret/agent/publish-public#token`). It posts over plain HTTP inside
the cluster, so its host must be a cluster service or a local port-forward. It also needs
--confirm-public, given only after a person has said yes.

Posts to the host's API v2. A new page needs a title and tags; when omitted the title is the page's
<title> (else its first <h1>, else the file or folder name) and the tags are "agent" plus "page" or
"bundle". A replacement (--id) sends only the metadata given: the host keeps the rest.

Prints the server's JSON (id, url, expires, kept) on success, and any `deprecated` notice to stderr. Exit codes: 0 published, 1 the server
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
import urllib.parse
import urllib.request
import zipfile
from html import unescape
from pathlib import Path

DEFAULT_HOST = "publish.lab.thelizardslut.fans"
HOST_VARIABLE = "PUBLISH_HOST"
TOKEN_VARIABLE = "PUBLISH_TOKEN"
PUBLIC_HOST = "web-publish.web-publish-public.svc.cluster.local:8081"
PUBLIC_HOST_VARIABLE = "PUBLISH_PUBLIC_HOST"
PUBLIC_TOKEN_VARIABLE = "PUBLISH_PUBLIC_TOKEN"
LOCAL_HOSTS = ("127.0.0.1", "localhost")
PUBLIC_WARNING = ("Public page: anyone on the internet with the URL can view it without a login, "
                  "for 2 hours unless --ttl says otherwise. Post nothing private.")
KEEP = -1
MAX_TTL = 30 * 24 * 3600
MAX_FILES = 2000
MAX_UNPACKED = 128 * 1024 * 1024
MAX_POSTED = 32 * 1024 * 1024
TIMEOUT = 120
HOST = re.compile(r"[A-Za-z0-9](?:[A-Za-z0-9.-]*[A-Za-z0-9])?(?::[0-9]{1,5})?\Z")
ARTIFACT_ID = re.compile(r"[A-Za-z0-9_-]{1,128}\Z")
API_PATH = "/api/v2/artifacts/"
GROUP_HEADER = "X-Artifact-Group"
FIELD_LIMITS = {"title": 200, "summary": 500, "author": 100, "source": 200}
MAX_TAGS = 10
MAX_TAG = 40
DEFAULT_TAG = "agent"
TITLE = re.compile(r"<title[^>]*>(.*?)</title>", re.IGNORECASE | re.DOTALL)
HEADING = re.compile(r"<h1[^>]*>(.*?)</h1>", re.IGNORECASE | re.DOTALL)
MARKUP = re.compile(r"<[^>]*>")


class Problem(Exception):
    """A failure to report in plain words; `code` is the exit code."""

    def __init__(self, message, code=2):
        super().__init__(message)
        self.code = code


def publish_token(environ, public=False):
    variable, secret = (PUBLIC_TOKEN_VARIABLE, "agent/publish-public#token") if public else (TOKEN_VARIABLE, "agent/publish#token")
    token = environ.get(variable, "").strip()
    if not token:
        raise Problem(f"{variable} is not set. Run this through the workshop-secrets MCP "
                      f"(run_with_secret, env {{\"{variable}\": \"{secret}\"}}). "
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


def parse_ttl(text):
    """--ttl as an int: -1 (keep) or 1 to 30 days in seconds."""
    try:
        ttl = int(text, 10)
    except ValueError:
        raise Problem(f"--ttl must be whole seconds or -1 (keep), not {text!r}. Nothing was posted.") from None
    if ttl != KEEP and not 1 <= ttl <= MAX_TTL:
        raise Problem(f"--ttl must be -1 (keep) or 1 to {MAX_TTL} seconds (30 days). Nothing was posted.")
    return ttl


def squash(text):
    return " ".join(text.split())


def default_title(path, kind, body):
    """The page's <title>, else its first <h1>, else the file or folder name."""
    html = body
    if kind == "application/zip":
        with zipfile.ZipFile(io.BytesIO(body)) as bundle:
            html = bundle.read("index.html")
    text = html[:1024 * 1024].decode("utf-8", "replace")
    for pattern in (TITLE, HEADING):
        found = pattern.search(text)
        if found:
            title = squash(unescape(MARKUP.sub("", found.group(1))))
            if title:
                return title[:FIELD_LIMITS["title"]]
    path = Path(path)
    return squash(path.name if path.is_dir() else path.stem)[:FIELD_LIMITS["title"]] or "page"


def parse_tags(text):
    tags = []
    for tag in text.split(","):
        tag = squash(tag).lower()
        if len(tag) > MAX_TAG:
            raise Problem(f"--tags: a tag is over {MAX_TAG} characters.")
        if tag and tag not in tags:
            tags.append(tag)
    if len(tags) > MAX_TAGS:
        raise Problem(f"--tags: {len(tags)} tags; at most {MAX_TAGS}.")
    return tags


def metadata(path, kind, body, given, replacing):
    """The query parameters to post. A new page gets defaults; a replacement only what was given."""
    fields = {}
    for name, limit in FIELD_LIMITS.items():
        value = squash(given.get(name) or "")
        if len(value) > limit:
            raise Problem(f"--{name} is over {limit} characters.")
        if value:
            fields[name] = value
    tags = parse_tags(given["tags"]) if given.get("tags") else []
    if not replacing:
        fields.setdefault("title", default_title(path, kind, body))
        if not tags:
            tags = [DEFAULT_TAG, "bundle" if kind == "application/zip" else "page"]
    if tags:
        fields["tags"] = ",".join(tags)
    if given.get("ttl") is not None:
        fields["ttl"] = str(parse_ttl(given["ttl"]))
    return fields


def base_url(environ, public=False):
    variable, default = (PUBLIC_HOST_VARIABLE, PUBLIC_HOST) if public else (HOST_VARIABLE, DEFAULT_HOST)
    host = environ.get(variable, "").strip() or default
    if not HOST.match(host):
        raise Problem(f"{variable} must be a host name (with an optional port), not a URL.")
    if not public:
        return f"https://{host}"
    name = host.rsplit(":", 1)[0].lower()
    if not (name.endswith(".svc.cluster.local") or name in LOCAL_HOSTS):
        raise Problem(f"{variable}: the public post is plain HTTP, so its host must be a cluster service "
                      "(*.svc.cluster.local) or a local port-forward (127.0.0.1). Nothing was posted.")
    return f"http://{host}"


class NoRedirect(urllib.request.HTTPRedirectHandler):
    """A redirect is never followed: the token goes to the publish host only."""

    def redirect_request(self, *args, **kwargs):
        return None


def send(url, kind, body, token, group=None):
    """POST the body, as a subpage of the head page `group` if given; return (status, response body as text)."""
    headers = {"Authorization": f"Bearer {token}", "Content-Type": kind, "Accept": "application/json"}
    if group:
        headers[GROUP_HEADER] = group
    request = urllib.request.Request(url, data=body, method="POST", headers=headers)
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


def call(url, method, token):
    """A GET or DELETE with the token; return (status, response body as text)."""
    request = urllib.request.Request(url, method=method, headers={
        "Authorization": f"Bearer {token}", "Accept": "application/json"})
    opener = urllib.request.build_opener(NoRedirect)
    try:
        with opener.open(request, timeout=TIMEOUT) as response:
            return response.status, response.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as error:
        with error:
            return error.code, error.read().decode("utf-8", "replace")
    except (urllib.error.URLError, OSError) as error:
        reason = getattr(error, "reason", error)
        raise Problem(f"Could not reach {url.split('/api/')[0]}: {reason}.", 1) from None


HINTS = {
    401: "the publish host did not accept the token",
    404: "the id is unknown or has expired; post without --id for a new page",
    413: "too large",
    415: "wrong content type",
    410: "this API version is retired: the skill needs the host's current version",
    422: "the metadata or the bundle breaks a rule (title 200, tags at most 10 of 40 characters; bundle: index.html at the root, relative paths, no links)",
}


GROUP_HINTS = {
    400: "a page joins a group only on its first post",
    404: "the group's head page is unknown or has expired",
    422: "a subpage cannot head a group: give the head page's id",
}


def publish(path, artifact_id, environ, post, given=None, public=False, group=None):
    if artifact_id is not None and not ARTIFACT_ID.match(artifact_id):
        raise Problem("--id must be the id an earlier post returned.")
    if group is not None:
        if artifact_id is not None:
            raise Problem("--group goes on a new page's first post only, not with --id: the host names the group "
                          "then. To replace a subpage, post it with its own --id. Nothing was posted.")
        if not ARTIFACT_ID.match(group):
            raise Problem("--group must be the head page's id, as an earlier post returned it. Nothing was posted.")
    kind, body = load(path)
    fields = metadata(path, kind, body, given or {}, artifact_id is not None)
    url = base_url(environ, public) + API_PATH + (artifact_id or "") + "?" + urllib.parse.urlencode(fields)
    token = publish_token(environ, public)
    status, text = post(url, kind, body, token, group)
    text = text.replace(token, "[token]")
    del token
    try:
        answer = json.loads(text)
    except ValueError:
        answer = None
    if isinstance(answer, dict) and answer.get("deprecated"):
        print(f"Deprecation notice from the publish host: {json.dumps(answer['deprecated'])}", file=sys.stderr)
    if status in (200, 201) and isinstance(answer, dict) and "url" in answer:
        return answer
    error = answer.get("error") if isinstance(answer, dict) else None
    hints = dict(HINTS, **GROUP_HINTS) if group else HINTS
    if not error:
        error = hints.get(status) or (" ".join(text.split())[:300] or "no reason given")
    elif status in hints:
        error = f"{error} ({hints[status]})"
    if 300 <= status < 400:
        error = "the publish host answered with a redirect, which is not followed (most likely to the SSO sign-in: the post path should skip it)"
    raise Problem(f"Refused: HTTP {status}: {error}", 1)


def manage(artifact_id, environ, request, public=False):
    """--list (artifact_id None) or --delete; returns the host's JSON answer."""
    if artifact_id is not None and not ARTIFACT_ID.match(artifact_id):
        raise Problem("--delete needs the id an earlier post or --list returned.")
    url = base_url(environ, public) + API_PATH.rstrip("/")
    method = "GET"
    if artifact_id is not None:
        url, method = f"{url}/{artifact_id}", "DELETE"
    token = publish_token(environ, public)
    status, text = request(url, method, token)
    text = text.replace(token, "[token]")
    del token
    try:
        answer = json.loads(text)
    except ValueError:
        answer = None
    if status == 200 and isinstance(answer, dict):
        return answer
    error = answer.get("error") if isinstance(answer, dict) else None
    if 300 <= status < 400:
        error = "the publish host answered with a redirect, which is not followed"
    raise Problem(f"Refused: HTTP {status}: {error or HINTS.get(status) or 'no reason given'}", 1)


def main(argv=None, environ=None, post=send, call=call):
    parser = argparse.ArgumentParser(
        description="Publish an HTML page, a zip bundle or a folder to the workshop's publish host.",
        epilog=f"The host is {HOST_VARIABLE} (default {DEFAULT_HOST}); the token is {TOKEN_VARIABLE}.")
    parser.add_argument("path", nargs="?",
                        help="an .html file, a .zip bundle, or a folder with index.html at its root")
    parser.add_argument("--id", dest="artifact_id", help="replace the page an earlier post returned this id for")
    parser.add_argument("--group", metavar="HEAD_ID",
                        help="post a new page as a subpage of the page with this id; the group shares one lifetime "
                             "(a post to any member renews all); first post only, never with --id")
    parser.add_argument("--ttl", help="seconds the page lives, at most 2592000 (30 days); -1 keeps it until deleted; "
                                      "default: the host's (12 hours, public 2 hours), or the page's own on --id")
    parser.add_argument("--list", action="store_true", help="print the pages on the instance as JSON; posts nothing")
    parser.add_argument("--delete", metavar="ID", help="delete this page (and a group's subpages); posts nothing")
    parser.add_argument("--title", help="the page title (max 200); default: its <title>, else first <h1>, else the file name")
    parser.add_argument("--tags", help='comma separated, at most 10 of 40 characters; default: "agent" and "page" or "bundle"')
    parser.add_argument("--summary", help="optional, max 500 characters")
    parser.add_argument("--author", help="optional, max 100 characters")
    parser.add_argument("--source", help="optional, max 200 characters")
    parser.add_argument("--public", action="store_true",
                        help=f"use the public-ready instance ({PUBLIC_HOST_VARIABLE}, default {PUBLIC_HOST}; "
                             f"token {PUBLIC_TOKEN_VARIABLE}): no login to view, on the internet, 2 hours")
    parser.add_argument("--confirm-public", action="store_true",
                        help="required with --public, once a person has agreed to a page anyone with the URL can view")
    arguments = parser.parse_args(argv)
    env = os.environ if environ is None else environ
    managing = arguments.list or arguments.delete is not None
    if arguments.list and arguments.delete is not None:
        parser.error("give --list or --delete, not both")
    if managing:
        extra = [f"--{n.replace('_', '-')}" for n in ("artifact_id", "group", "ttl", "title", "tags", "summary", "author",
                                                       "source", "confirm_public") if getattr(arguments, n)]
        if arguments.path or extra:
            parser.error("--list and --delete take no page and no " + (", ".join(extra) or "PATH"))
        try:
            answer = manage(arguments.delete, env, call, arguments.public)
        except Problem as problem:
            print(problem, file=sys.stderr)
            return problem.code
        print(json.dumps(answer))
        return 0
    if not arguments.path:
        parser.error("give a page to publish, or --list or --delete")
    given = {name: getattr(arguments, name) for name in ("title", "tags", "summary", "author", "source", "ttl")}
    if arguments.ttl is not None:
        try:
            parse_ttl(arguments.ttl)
        except Problem as problem:
            print(problem, file=sys.stderr)
            return problem.code
    if arguments.confirm_public and not arguments.public:
        print("--confirm-public goes with --public only. Nothing was posted.", file=sys.stderr)
        return 2
    if arguments.public:
        print(PUBLIC_WARNING, file=sys.stderr)
        if not arguments.confirm_public:
            print("Ask a person first, then run again with --confirm-public. Nothing was posted.", file=sys.stderr)
            return 2
    try:
        answer = publish(arguments.path, arguments.artifact_id, env, post, given, arguments.public, arguments.group)
    except Problem as problem:
        print(problem, file=sys.stderr)
        return problem.code
    print(json.dumps(answer))
    return 0


if __name__ == "__main__":
    sys.exit(main())
