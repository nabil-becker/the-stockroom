"""Secrets MCP server: lets agents *use* OpenBao secrets without seeing them.

Installed by the workshop-secrets-mcp Feature (see its NOTES.md for the design
and the threat model). In short:

- Its own OpenBao identity can list/describe every secret by name, but read
  values only under secret/agent/ - the copies the operator deliberately made
  for agents.
- No tool ever returns a secret value. run_with_secret injects values into
  a command's environment or temp files and masks them in its output.
- Masking stops accidental exposure, not a hostile agent (a command can
  transform a value before printing it). The boundary is what's put under
  secret/agent/: keep those credentials narrow.

Login, tried in this order:
1. Kubernetes: when a ServiceAccount token file exists, `bao write
   auth/kubernetes/login role=<role> jwt=@<file>` (the JWT never goes on a
   command line).
2. AppRole: the files mcp-role-id and mcp-secret-id in WORKSHOP_MCP_DIR.

Configuration (environment, then the Feature's options file, then defaults):
    BAO_ADDR                  OpenBao address (default https://openbao.lab.thelizardslut.fans)
    WORKSHOP_MCP_K8S_ROLE     Kubernetes auth role (default coder-workspace)
    WORKSHOP_MCP_K8S_TOKEN    ServiceAccount token file
                              (default /var/run/secrets/kubernetes.io/serviceaccount/token)
    WORKSHOP_MCP_DIR          where the AppRole files and the audit log live
                              (default /var/lib/devcontainer-features/workshop-secrets-mcp)
    WORKSHOP_MCP_AUDIT_LOG    audit log path (default <WORKSHOP_MCP_DIR>/mcp-audit.log)
    WORKSHOP_MCP_COMMAND_RULES  command rules file (default commands.rules beside this file)
    WORKSHOP_MCP_OPTIONS      options file written by install.sh (default options.env beside this file)

Run with --check to try the login and print how it went (never a token).
"""

from __future__ import annotations

import base64
import binascii
import datetime
import json
import os
import shlex
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
import urllib.parse
from pathlib import Path
from typing import Any

from mcp.server.mcpserver import MCPServer
from mcp.server.mcpserver.exceptions import ToolError

KV_MOUNT = "secret"
AGENT_PREFIX = "agent/"
MIN_SECRET_LENGTH = 8
MAX_OUTPUT_BYTES = 64 * 1024
MAX_TIMEOUT_S = 600
MASK = "***"

HERE = Path(__file__).resolve().parent
OPTIONS_FILE = Path(os.environ.get("WORKSHOP_MCP_OPTIONS", HERE / "options.env"))


def _options_file() -> dict[str, str]:
    """KEY=value lines (shell-quoted) that install.sh wrote from the Feature's options."""
    values: dict[str, str] = {}
    try:
        for line in OPTIONS_FILE.read_text().splitlines():
            key, sep, raw = line.partition("=")
            if sep and key in ("BAO_ADDR", "WORKSHOP_MCP_K8S_ROLE"):
                parts = shlex.split(raw)
                if parts:
                    values[key] = parts[0]
    except (OSError, ValueError):
        pass
    return values


_OPTIONS = _options_file()


def _setting(name: str, default: str) -> str:
    return os.environ.get(name) or _OPTIONS.get(name) or default


STATE_DIR = Path(os.environ.get("WORKSHOP_MCP_DIR", "/var/lib/devcontainer-features/workshop-secrets-mcp"))
AUDIT_LOG = Path(os.environ.get("WORKSHOP_MCP_AUDIT_LOG", STATE_DIR / "mcp-audit.log"))
BAO_ADDR = _setting("BAO_ADDR", "https://openbao.lab.thelizardslut.fans")
K8S_ROLE = _setting("WORKSHOP_MCP_K8S_ROLE", "coder-workspace")
K8S_TOKEN_FILE = Path(os.environ.get("WORKSHOP_MCP_K8S_TOKEN", "/var/run/secrets/kubernetes.io/serviceaccount/token"))

# Kept from the agent's environment so ordinary tools work; everything else
# (notably any BAO_TOKEN/GITHUB_TOKEN the agent's own process has) is not
# passed on.
INHERITED_ENV = ("PATH", "HOME", "LANG", "LC_ALL", "TERM", "TZ", "SSL_CERT_FILE", "SSL_CERT_DIR")


class SecretsError(ToolError):
    """A refusal or failure reported to the agent as a tool error. Only
    these messages reach the model; any other exception is a crash, and the
    SDK keeps its text on the server - so an unexpected error can't carry a
    value into the model's context."""


class SecretNotFound(SecretsError):
    """OpenBao answered that nothing is stored at the path."""


class OpenBao:
    """Minimal OpenBao client over the bao CLI, logged in with the
    Kubernetes ServiceAccount when there is one, else with AppRole."""

    def __init__(self, addr: str, state_dir: Path, k8s_token_file: Path | None = None, k8s_role: str | None = None):
        self.addr = addr
        self.state_dir = state_dir
        self.k8s_token_file = K8S_TOKEN_FILE if k8s_token_file is None else k8s_token_file
        self.k8s_role = K8S_ROLE if k8s_role is None else k8s_role
        self._token: str | None = None
        self._expires = 0.0
        self._lock = threading.Lock()
        self.login_info: dict[str, Any] = {}

    def _run(self, args: list[str], token: str | None) -> Any:
        env = {k: os.environ[k] for k in INHERITED_ENV if k in os.environ}
        env["BAO_ADDR"] = self.addr
        if token:
            env["BAO_TOKEN"] = token
        try:
            proc = subprocess.run(["bao", *args], env=env, capture_output=True, text=True, timeout=60, check=False)
        except FileNotFoundError:
            raise SecretsError("The bao CLI is not installed (add the openbao Feature).") from None
        if proc.returncode != 0:
            # bao exits 2 for every failure; only "not found" leaves stdout empty and says so on stderr.
            if not proc.stdout.strip() and proc.stderr.startswith("No value found at "):
                raise SecretNotFound(f"No secret at that path: bao {args[0]} {args[1] if len(args) > 1 else ''}")
            # Only the verb and the exit code: bao's own output is never repeated.
            raise SecretsError(f"OpenBao request failed: bao {args[0]} {args[1] if len(args) > 1 else ''} (exit {proc.returncode})")
        return json.loads(proc.stdout) if proc.stdout.strip() else None

    def _keep(self, out: Any, via: str) -> None:
        auth = (out or {}).get("auth") or {}
        if not auth.get("client_token"):
            raise SecretsError(f"{via} login returned no token.")
        lease = max(60, int(auth.get("lease_duration") or 3600))
        self._token = auth["client_token"]
        # Renew a minute early, or halfway through a lease of two minutes or less.
        self._expires = time.monotonic() + max(lease - 60, lease / 2)
        self.login_info = {"via": via, "policies": sorted(auth.get("policies") or []), "lease_seconds": lease}

    def _login_kubernetes(self) -> None:
        out = self._run(
            ["write", "-format=json", "auth/kubernetes/login", f"role={self.k8s_role}", f"jwt=@{self.k8s_token_file}"],
            None,
        )
        self._keep(out, "kubernetes")

    def _login_approle(self) -> None:
        role_file = self.state_dir / "mcp-role-id"
        secret_file = self.state_dir / "mcp-secret-id"
        if not role_file.exists() or not secret_file.exists():
            raise SecretsError(f"no AppRole credentials in {self.state_dir} (mcp-role-id and mcp-secret-id)")
        role_id = role_file.read_text().strip()
        out = self._run(["write", "-format=json", "auth/approle/login", f"role_id={role_id}", f"secret_id=@{secret_file}"], None)
        self._keep(out, "approle")

    def _login(self) -> None:
        reasons = []
        if self.k8s_token_file.is_file():
            try:
                self._login_kubernetes()
                _audit({"tool": "login", "via": "kubernetes", "ok": True})
                return
            except SecretsError as e:
                reasons.append(f"Kubernetes login as role '{self.k8s_role}' failed ({e})")
        else:
            reasons.append(f"no Kubernetes ServiceAccount token at {self.k8s_token_file}")
        try:
            self._login_approle()
            _audit({"tool": "login", "via": "approle", "ok": True})
            return
        except SecretsError as e:
            reasons.append(f"AppRole: {e}")
        _audit({"tool": "login", "ok": False})
        raise SecretsError(
            "OpenBao login failed. Two ways to log in, neither worked: "
            + "; ".join(reasons)
            + ". Run the server in a Kubernetes pod with a ServiceAccount the role trusts, or have the operator place the AppRole files."
        )

    def call(self, args: list[str]) -> Any:
        with self._lock:
            if not self._token or time.monotonic() >= self._expires:
                self._login()
            token = self._token
        return self._run(args, token)

    def kv_list(self, path: str) -> list[str]:
        out = self.call(["kv", "list", f"-mount={KV_MOUNT}", "-format=json", *([path] if path else [])])
        return list(out or [])

    def kv_metadata(self, path: str) -> dict[str, Any]:
        out = self.call(["kv", "metadata", "get", f"-mount={KV_MOUNT}", "-format=json", path])
        return (out or {}).get("data") or {}

    def kv_data(self, path: str) -> dict[str, str]:
        out = self.call(["kv", "get", f"-mount={KV_MOUNT}", "-format=json", path])
        return ((out or {}).get("data") or {}).get("data") or {}


def _normalize(path: str) -> str:
    path = path.strip().strip("/")
    if path.startswith(f"{KV_MOUNT}/"):
        path = path[len(KV_MOUNT) + 1 :]
    if ".." in path.split("/"):
        raise SecretsError("Path must not contain '..'.")
    return path


def _injectable(path: str) -> bool:
    return _normalize(path).startswith(AGENT_PREFIX)


def _parse_ref(ref: str) -> tuple[str, str]:
    if "#" not in ref:
        raise SecretsError(f"'{ref}' isn't 'path#field' (e.g. agent/github#token).")
    path, field = ref.rsplit("#", 1)
    path = _normalize(path)
    if not path or not field:
        raise SecretsError(f"'{ref}' isn't 'path#field'.")
    return path, field


def mask_variants(value: str) -> set[str]:
    """The forms a value is likely to show up in, all of which get masked."""
    raw = value.encode()
    forms = {
        value,
        base64.b64encode(raw).decode(),
        base64.b64encode(raw).decode().rstrip("="),
        base64.urlsafe_b64encode(raw).decode(),
        base64.urlsafe_b64encode(raw).decode().rstrip("="),
        urllib.parse.quote(value, safe=""),
        urllib.parse.quote_plus(value),
        binascii.hexlify(raw).decode(),
        binascii.hexlify(raw).decode().upper(),
    }
    # Multi-line values (keys, certs) also leak line by line.
    forms.update(line for line in value.splitlines() if len(line) >= MIN_SECRET_LENGTH)
    return {f for f in forms if len(f) >= MIN_SECRET_LENGTH}


def mask(text: str, secrets: list[str]) -> str:
    variants: set[str] = set()
    for s in secrets:
        variants |= mask_variants(s)
    # Longest first, so a value inside a longer encoding is masked whole.
    for v in sorted(variants, key=len, reverse=True):
        text = text.replace(v, MASK)
    return text


COMMAND_RULES_FILE = Path(os.environ.get("WORKSHOP_MCP_COMMAND_RULES", HERE / "commands.rules"))


def parse_rules(text: str) -> list[tuple[bool, str]]:
    """gitignore-style rules: one pattern per line (commas also split, for
    KV metadata), '#' comments, a plain pattern excludes, '!pattern'
    re-includes. Returns (excluded, pattern) in order."""
    rules = []
    # Comments go first, per line: splitting on commas before that would
    # turn a comment containing a comma into rules.
    for raw_line in text.splitlines():
        if raw_line.strip().startswith("#"):
            continue
        for raw in raw_line.split(","):
            item = raw.strip()
            if not item:
                continue
            if item.startswith("!"):
                rules.append((False, item[1:].strip()))
            else:
                rules.append((True, item))
    return [(ex, p) for ex, p in rules if p]


def command_excluded(command0: str, rules: list[tuple[bool, str]]) -> str | None:
    """Last matching rule wins; no match means allowed. A pattern with '/'
    matches the full path, otherwise the base name. Both the name as given
    and the real binary behind it (e.g. /bin/sh -> dash) are checked, and
    the command is refused if either is excluded. Returns the deciding
    pattern when excluded."""
    import fnmatch

    names = {command0}
    resolved = shutil.which(command0)
    if resolved:
        names |= {resolved, os.path.realpath(resolved)}
    for name in names:
        verdict = None
        for excluded, pattern in rules:
            subject = name if "/" in pattern else os.path.basename(name)
            if fnmatch.fnmatchcase(subject, pattern):
                verdict = pattern if excluded else None
        if verdict:
            return verdict
    return None


def global_rules() -> list[tuple[bool, str]]:
    try:
        return parse_rules(COMMAND_RULES_FILE.read_text())
    except FileNotFoundError:
        return []


def _masked_output(data: bytes, secrets: list[str]) -> tuple[str, bool]:
    # Mask the whole output first, then truncate: cutting first could split
    # a value across the boundary and leave half of it unmasked.
    text = mask(data.decode("utf-8", errors="replace"), secrets)
    if len(text.encode()) <= MAX_OUTPUT_BYTES:
        return text, False
    return text.encode()[:MAX_OUTPUT_BYTES].decode("utf-8", errors="ignore"), True


def _audit(entry: dict[str, Any]) -> None:
    try:
        AUDIT_LOG.parent.mkdir(parents=True, exist_ok=True)
        entry = {"time": datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds"), **entry}
        fd = os.open(AUDIT_LOG, os.O_WRONLY | os.O_CREAT | os.O_APPEND | os.O_NOFOLLOW, 0o600)
        with os.fdopen(fd, "a", encoding="utf-8") as f:
            f.write(json.dumps(entry) + "\n")
    except OSError:
        pass  # Auditing must never break a call.


bao = OpenBao(BAO_ADDR, STATE_DIR)
server = MCPServer(
    name="workshop-secrets",
    instructions=(
        "Use OpenBao secrets without seeing them. list_secrets/describe_secret show names only. "
        "run_with_secret runs a command with secrets from secret/agent/ injected as env vars or files; "
        "its output has the values masked. Never try to print or transform an injected value."
    ),
)


@server.tool()
def list_secrets(path: str = "") -> dict[str, Any]:
    """List secret names under a path in OpenBao's KV store (folders end in '/'). Never returns values."""
    p = _normalize(path)
    return {"path": p, "entries": bao.kv_list(p)}


@server.tool()
def describe_secret(path: str) -> dict[str, Any]:
    """Describe a secret without revealing it: version, last update, whether run_with_secret can inject it,
    its field names (for injectable secrets) and the command rules (gitignore-style excludes) that apply to it."""
    p = _normalize(path)
    meta = bao.kv_metadata(p)
    custom = meta.get("custom_metadata") or {}
    rules = global_rules() + parse_rules(custom.get("commands") or "")
    result: dict[str, Any] = {
        "path": p,
        "current_version": meta.get("current_version"),
        "updated_time": meta.get("updated_time"),
        "injectable": _injectable(p),
        "command_rules": [("" if ex else "!") + pat for ex, pat in rules] or "none (all commands allowed)",
    }
    if _injectable(p):
        result["fields"] = sorted(bao.kv_data(p).keys())
    return result


@server.tool()
def secret_exists(path: str, field: str | None = None) -> bool:
    """Whether a secret (and optionally one of its fields) exists. Field checks only work for injectable secrets.
    A failed login or an unreachable OpenBao is an error, not False."""
    p = _normalize(path)
    try:
        bao.kv_metadata(p)
    except SecretNotFound:
        return False
    if field is None:
        return True
    if not _injectable(p):
        raise SecretsError("Field names are only visible for secrets under secret/agent/.")
    return field in bao.kv_data(p)


@server.tool()
def check_access(path: str) -> dict[str, Any]:
    """Whether run_with_secret may inject this secret (only paths under secret/agent/ can be)."""
    p = _normalize(path)
    return {"path": p, "injectable": _injectable(p), "rule": "only secret/agent/* can be injected"}


@server.tool()
def run_with_secret(
    command: list[str],
    env: dict[str, str] | None = None,
    files: dict[str, str] | None = None,
    cwd: str | None = None,
    timeout_s: int = 60,
) -> dict[str, Any]:
    """Run a command (argv list, no shell) with secrets injected, returning its exit code and masked output.

    env:   {"GITHUB_TOKEN": "agent/github#token"} - set in the command's environment only.
    files: {"KUBECONFIG": "agent/kube#config"} - written to a 0600 temp file whose path is in
           $SECRET_FILE_<NAME> (here $SECRET_FILE_KUBECONFIG), deleted afterwards.
    Only secret/agent/* can be injected. Values never appear in the result.
    """
    if not command or not all(isinstance(a, str) and a for a in command):
        raise SecretsError("command must be a non-empty list of strings (argv, no shell).")
    timeout_s = max(1, min(int(timeout_s), MAX_TIMEOUT_S))
    env = env or {}
    files = files or {}
    for name in [*env, *files]:
        if not name.replace("_", "").isalnum() or name[0].isdigit():
            raise SecretsError(f"'{name}' isn't a valid variable name.")

    refs = {**{k: v for k, v in env.items()}, **{f"__file__{k}": v for k, v in files.items()}}
    values: dict[str, str] = {}
    secret_cache: dict[str, dict[str, str]] = {}
    for key, ref in refs.items():
        path, field = _parse_ref(ref)
        if not _injectable(path):
            raise SecretsError(f"'{path}' can't be injected: only secret/agent/* can (copy a narrow credential there).")
        # Global rules (commands.rules) first, then the secret's own
        # "commands" metadata, so a per-secret rule can override.
        per_secret = (bao.kv_metadata(path).get("custom_metadata") or {}).get("commands") or ""
        deciding = command_excluded(command[0], global_rules() + parse_rules(per_secret))
        if deciding:
            raise SecretsError(f"'{command[0]}' is excluded for '{path}' (rule '{deciding}'; see commands.rules and the secret's 'commands' metadata).")
        if path not in secret_cache:
            secret_cache[path] = bao.kv_data(path)
        if field not in secret_cache[path]:
            raise SecretsError(f"'{path}' has no field '{field}'.")
        value = str(secret_cache[path][field])
        if len(value) < MIN_SECRET_LENGTH:
            raise SecretsError(f"'{path}#{field}' is shorter than {MIN_SECRET_LENGTH} characters, too short to mask reliably.")
        values[key] = value

    child_env = {k: os.environ[k] for k in INHERITED_ENV if k in os.environ}
    tmpdir = tempfile.mkdtemp(prefix="workshop-secrets-")
    os.chmod(tmpdir, 0o700)
    started = time.monotonic()
    exit_code: int | None = None
    timed_out = False
    try:
        for key, value in values.items():
            if key.startswith("__file__"):
                name = key[len("__file__") :]
                fpath = os.path.join(tmpdir, name)
                fd = os.open(fpath, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
                with os.fdopen(fd, "w") as fh:
                    fh.write(value)
                child_env[f"SECRET_FILE_{name}"] = fpath
            else:
                child_env[key] = value

        try:
            proc = subprocess.Popen(
                command,
                env=child_env,
                cwd=cwd or os.getcwd(),
                stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                start_new_session=True,
            )
        except FileNotFoundError:
            raise SecretsError(f"Command not found: {command[0]}") from None
        try:
            out, err = proc.communicate(timeout=timeout_s)
            exit_code = proc.returncode
        except subprocess.TimeoutExpired:
            timed_out = True
            os.killpg(proc.pid, signal.SIGKILL)
            out, err = proc.communicate()
            exit_code = proc.returncode
    finally:
        shutil.rmtree(tmpdir, ignore_errors=True)
        _audit(
            {
                "tool": "run_with_secret",
                "command": os.path.basename(command[0]),
                "secrets": sorted({_parse_ref(r)[0] + "#" + _parse_ref(r)[1] for r in refs.values()}),
                "exit_code": exit_code,
                "timed_out": timed_out,
                "seconds": round(time.monotonic() - started, 2),
            }
        )

    secrets = list(values.values())
    stdout, out_trunc = _masked_output(out, secrets)
    stderr, err_trunc = _masked_output(err, secrets)
    return {
        "exit_code": exit_code,
        "timed_out": timed_out,
        "stdout": stdout,
        "stderr": stderr,
        "truncated": out_trunc or err_trunc,
    }


def check() -> int:
    """Try the login and say how it went: the path used, the policies, the lease. Never a token."""
    try:
        bao._login()
    except SecretsError as e:
        print(f"workshop-secrets-mcp: login failed: {e}")
        return 1
    info = bao.login_info
    print(f"workshop-secrets-mcp: logged in via {info['via']} at {bao.addr}; policies: {', '.join(info['policies'])}; lease {info['lease_seconds']}s")
    return 0


if __name__ == "__main__":
    if "--check" in sys.argv[1:]:
        sys.exit(check())
    server.run("stdio")
