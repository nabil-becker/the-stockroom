#!/usr/bin/env python3
"""The login paths of the workshop-secrets-mcp server (src/workshop-secrets-mcp), against a fake bao.

    kubernetes    used when the ServiceAccount token file is there, with the role asked for, the JWT
                  given as @file; its token then carries the later calls, even on a 60-second
                  lease; the policies reported
    fallback      a failed Kubernetes login falls back to the AppRole files
    neither       a clear error naming both ways
    no leaks      the JWT, secret_id and tokens appear in no error message, no audit line, and the
                  JWT in no command line
    audit         the log is owner-only and never written through a symlink
    check         --check prints the path, policies and lease, never a token
    options       baoAddr and k8sRole come from the options file when no environment sets them

Needs a python with the mcp package (WORKSHOP_MCP_TEST_PYTHON, see run_tests.sh).
"""
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
SRC = HERE.parents[2] / "src" / "workshop-secrets-mcp"

WORK = Path(tempfile.mkdtemp(prefix="wsm-login-"))
JWT = "eyJ.JWT-SENTINEL-1234567890"
SECRET_ID = "secret-id-SENTINEL-1234567890"
K8S_TOKEN = "hvs.K8S-TOKEN-SENTINEL"
APPROLE_TOKEN = "hvs.APPROLE-TOKEN-SENTINEL"
SENTINELS = (JWT, SECRET_ID, K8S_TOKEN, APPROLE_TOKEN)

bindir = WORK / "bin"
bindir.mkdir()
cfg_dir = WORK / "fake"
cfg_dir.mkdir()
wrapper = bindir / "bao"
wrapper.write_text(f'#!/bin/sh\nexec "{sys.executable}" "{HERE / "fake_bao.py"}" "{cfg_dir}" "$@"\n')
wrapper.chmod(0o755)

state = WORK / "state"
state.mkdir()
jwt_file = WORK / "token"
jwt_file.write_text(JWT + "\n")
AUDIT = WORK / "audit.log"

os.environ["PATH"] = f"{bindir}:{os.environ['PATH']}"
os.environ["WORKSHOP_MCP_AUDIT_LOG"] = str(AUDIT)
os.environ["WORKSHOP_MCP_DIR"] = str(state)
os.environ["WORKSHOP_MCP_K8S_TOKEN"] = str(WORK / "none")
os.environ["WORKSHOP_MCP_OPTIONS"] = str(WORK / "no-options.env")
for var in ("BAO_ADDR", "WORKSHOP_MCP_K8S_ROLE"):
    os.environ.pop(var, None)
sys.path.insert(0, str(SRC))
import workshop_secrets_mcp as m  # noqa: E402

failed = 0


def check(name, cond):
    global failed
    print(("PASS " if cond else "FAIL ") + name)
    if not cond:
        failed += 1


def setup(k8s="ok", approle="ok", approle_files=True, k8s_token=True, lease=3600):
    (cfg_dir / "config.json").write_text(
        json.dumps({"lease": lease, "k8s": k8s, "approle": approle, "jwt": JWT, "role": "coder-workspace", "k8s_token": K8S_TOKEN, "approle_token": APPROLE_TOKEN})
    )
    (cfg_dir / "calls.log").write_text("")
    AUDIT.unlink(missing_ok=True)
    for name in ("mcp-role-id", "mcp-secret-id"):
        (state / name).unlink(missing_ok=True)
    if approle_files:
        (state / "mcp-role-id").write_text("role-id-value\n")
        (state / "mcp-secret-id").write_text(SECRET_ID + "\n")
    return m.OpenBao("http://bao.test", state, jwt_file if k8s_token else WORK / "none", "coder-workspace")


def calls():
    return [json.loads(line) for line in (cfg_dir / "calls.log").read_text().splitlines()]


def logins(cs):
    return [c["args"][2] for c in cs if c["args"][0] == "write"]


# Kubernetes first.
b = setup()
check("kv list works through the Kubernetes login", b.kv_list("") == ["agent/"])
cs = calls()
check("only the Kubernetes login ran, AppRole files untouched", logins(cs) == ["auth/kubernetes/login"])
check("the later call carried the Kubernetes token", cs[-1]["token"] == K8S_TOKEN)
check("role passed, JWT given as @file and not on any command line", "role=coder-workspace" in cs[0]["args"] and f"jwt=@{jwt_file}" in cs[0]["args"] and not any(JWT in a for c in cs for a in c["args"]))
check("policies and lease kept for --check", b.login_info == {"via": "kubernetes", "policies": ["agent-metadata", "github-agent", "mcp-runner"], "lease_seconds": 3600})
b.kv_list("")
check("token cached: no second login", logins(calls()) == ["auth/kubernetes/login"])
b._expires = 0
b.kv_list("")
check("expired token logs in again", logins(calls()) == ["auth/kubernetes/login"] * 2)

b = setup(lease=60)
b.kv_list("")
b.kv_list("")
check("a 60-second lease is still cached: no login per call", logins(calls()) == ["auth/kubernetes/login"])

b = setup(approle_files=False)
b.k8s_role = "other-role"
try:
    b.kv_list("")
    ok = False
except m.SecretsError:
    ok = True
check("another role is passed through (login refused by the fake, no AppRole files to fall back on)", ok and "role=other-role" in calls()[0]["args"])

# Fallback.
b = setup(k8s="fail")
check("a failed Kubernetes login falls back to AppRole", b.kv_list("") == ["agent/"])
cs = calls()
check("Kubernetes tried first, then AppRole", logins(cs) == ["auth/kubernetes/login", "auth/approle/login"])
check("the later call carried the AppRole token", cs[-1]["token"] == APPROLE_TOKEN and b.login_info["via"] == "approle")

b = setup(k8s_token=False)
check("no ServiceAccount token: AppRole only, Kubernetes never asked", b.kv_list("") == ["agent/"] and logins(calls()) == ["auth/approle/login"])

# Neither.
msgs = []
for label, kwargs in {
    "k8s refused, no AppRole files": dict(k8s="fail", approle_files=False),
    "k8s refused, AppRole refused": dict(k8s="fail", approle="fail"),
    "nothing available": dict(k8s_token=False, approle_files=False),
    "no token file, AppRole refused": dict(k8s_token=False, approle="fail"),
}.items():
    b = setup(**kwargs)
    try:
        b.kv_list("")
        msg = None
    except m.SecretsError as e:
        msg = str(e)
    msgs.append(msg)
    check(f"{label}: a clear error naming both ways", msg is not None and "Kubernetes" in msg and "AppRole" in msg and "neither worked" in msg)
    check(f"{label}: no value in the error", msg is not None and not any(s in msg for s in SENTINELS))
    audit = AUDIT.read_text()
    check(f"{label}: audit log has the failure and no value", '"ok": false' in audit and not any(s in audit for s in SENTINELS))

# Audit log after a success.
b = setup()
b.kv_list("")
audit = AUDIT.read_text()
check("audit log records the login path and no value", '"via": "kubernetes"' in audit and not any(s in audit for s in SENTINELS))
check("audit log is owner-only", oct(AUDIT.stat().st_mode & 0o777) == "0o600")

bait = WORK / "bait"
bait.write_text("")
b = setup()
AUDIT.symlink_to(bait)
b.kv_list("")
check("audit log not written through a symlink", bait.read_text() == "")
AUDIT.unlink()

# --check.
env = {"PATH": os.environ["PATH"], "WORKSHOP_MCP_AUDIT_LOG": str(AUDIT), "WORKSHOP_MCP_DIR": str(state), "WORKSHOP_MCP_K8S_TOKEN": str(jwt_file), "WORKSHOP_MCP_OPTIONS": str(WORK / "no-options.env")}
setup()
r = subprocess.run([sys.executable, "-I", str(SRC / "workshop_secrets_mcp.py"), "--check"], env=env, capture_output=True, text=True)
check("--check reports the path, policies and lease", r.returncode == 0 and "via kubernetes" in r.stdout and "agent-metadata, github-agent, mcp-runner" in r.stdout and "lease 3600s" in r.stdout)
check("--check prints no token", not any(s in r.stdout + r.stderr for s in SENTINELS))
setup(k8s="fail", approle="fail")
r = subprocess.run([sys.executable, "-I", str(SRC / "workshop_secrets_mcp.py"), "--check"], env=env, capture_output=True, text=True)
check("--check fails with the reason and no value", r.returncode == 1 and "login failed" in r.stdout and not any(s in r.stdout + r.stderr for s in SENTINELS))

# The options file feeds the address and the role; the environment wins.
opts = WORK / "options.env"
opts.write_text("# c\nBAO_ADDR=https://bao.example.test\nWORKSHOP_MCP_K8S_ROLE=my\\ role\nOTHER=ignored\n")
probe = "import workshop_secrets_mcp as m; print(m.BAO_ADDR, '|', m.K8S_ROLE)"
base = {"PATH": os.environ["PATH"], "PYTHONPATH": str(SRC), "WORKSHOP_MCP_OPTIONS": str(opts)}
out = subprocess.run([sys.executable, "-c", probe], env=base, capture_output=True, text=True).stdout.strip()
check("options file sets the address and role", out == "https://bao.example.test | my role")
out = subprocess.run([sys.executable, "-c", probe], env={**base, "BAO_ADDR": "https://env.test", "WORKSHOP_MCP_K8S_ROLE": "envrole"}, capture_output=True, text=True).stdout.strip()
check("environment beats the options file", out == "https://env.test | envrole")
out = subprocess.run([sys.executable, "-c", probe], env={**base, "WORKSHOP_MCP_OPTIONS": str(WORK / "missing")}, capture_output=True, text=True).stdout.strip()
check("defaults without either", out == "https://openbao.lab.thelizardslut.fans | coder-workspace")

import shutil  # noqa: E402

shutil.rmtree(WORK, ignore_errors=True)
sys.exit(1 if failed else 0)
