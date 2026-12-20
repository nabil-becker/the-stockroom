#!/usr/bin/env python3
"""install.sh of the workshop-secrets-mcp Feature (src/workshop-secrets-mcp), into a throwaway root with DESTDIR.

    the tree        server, commands.rules, options.env, the state folder (sticky, world-writable), the Taskfile
    the options     baoAddr and k8sRole land in options.env, shell-quoted; installTaskfile false leaves no Taskfile
    the refusals    a bad mcpVersion or k8sRole stops the install before anything is written
    idempotent      a second run succeeds

The venv is skipped (WORKSHOP_MCP_SKIP_VENV=1): it needs the network; the container test covers it.
"""
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

SRC = Path(__file__).resolve().parents[3] / "src" / "workshop-secrets-mcp"
failed = 0


def check(name, cond):
    global failed
    print(("PASS " if cond else "FAIL ") + name)
    if not cond:
        failed += 1


def install(root, **options):
    env = {"PATH": os.environ["PATH"], "DESTDIR": str(root), "WORKSHOP_MCP_SKIP_VENV": "1", **options}
    return subprocess.run(["bash", str(SRC / "install.sh")], env=env, capture_output=True, text=True)


root = Path(tempfile.mkdtemp(prefix="wsm-feature-"))
app = root / "opt/workshop-secrets-mcp"
state = root / "var/lib/devcontainer-features/workshop-secrets-mcp"

r = install(root)
check("default install succeeds", r.returncode == 0)
check("server and rules installed", (app / "workshop_secrets_mcp.py").is_file() and (app / "commands.rules").is_file())
check("options.env holds the defaults", (app / "options.env").read_text().splitlines()[1:] == ["BAO_ADDR=https://openbao.lab.thelizardslut.fans", "WORKSHOP_MCP_K8S_ROLE=coder-workspace"])
check("state folder is sticky and world-writable", oct(state.stat().st_mode & 0o7777) == "0o1777")
check("Taskfile installed", (root / "usr/local/share/go-task/includes.d/workshop-secrets-mcp.yml").is_file())
check("a second run succeeds", install(root).returncode == 0)

r = install(root, BAOADDR="https://bao.example.test", K8SROLE="other-role", INSTALLTASKFILE="false")
check("options land in options.env", "BAO_ADDR=https://bao.example.test" in (app / "options.env").read_text() and "WORKSHOP_MCP_K8S_ROLE=other-role" in (app / "options.env").read_text())

fresh = Path(tempfile.mkdtemp(prefix="wsm-feature-"))
install(fresh, INSTALLTASKFILE="false")
check("installTaskfile false leaves no Taskfile", not (fresh / "usr/local/share/go-task/includes.d/workshop-secrets-mcp.yml").exists())

bad = Path(tempfile.mkdtemp(prefix="wsm-feature-"))
r = install(bad, MCPVERSION="2.3.0; rm -rf /")
check("a bad mcpVersion is refused before anything is written", r.returncode != 0 and "not a version" in r.stderr and not (bad / "opt").exists())
r = install(bad, K8SROLE="a b")
check("a bad k8sRole is refused", r.returncode != 0 and "k8sRole" in r.stderr and not (bad / "opt").exists())

for d in (root, fresh, bad):
    shutil.rmtree(d, ignore_errors=True)
sys.exit(1 if failed else 0)
