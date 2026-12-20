#!/usr/bin/env python3
"""The workshop-secrets-mcp server (src/workshop-secrets-mcp) against a throwaway OpenBao dev server.

Started by run_tests.sh, which sets up the dev server, the AppRole and the test secrets and passes
BAO_ADDR and WORKSHOP_MCP_DIR. The tools, the masking, the command rules and the MCP protocol layer,
over the AppRole login (the Kubernetes path has its own tests in test_login.py). Prints PASS/FAIL per
check; exits 1 on any FAIL.
"""

import asyncio
import base64
import glob
import json
import os
import sys
import tempfile
import time
import urllib.parse
from pathlib import Path

SRC = Path(__file__).resolve().parents[3] / "src" / "workshop-secrets-mcp"
sys.path.insert(0, str(SRC))
os.environ["GITHUB_TOKEN"] = "agent-own-token-must-not-leak"  # the agent's own env
os.environ["WORKSHOP_MCP_K8S_TOKEN"] = "/nonexistent/serviceaccount/token"  # force the AppRole path
os.environ["WORKSHOP_MCP_OPTIONS"] = "/nonexistent/options.env"

import workshop_secrets_mcp as m  # noqa: E402

GH = "ghp_test_value_1234567890"
FILE_SECRET = "-----BEGIN KEY-----\nline-one-of-the-key\nline-two-of-the-key\n-----END KEY-----\n"
failed = 0


def check(name, cond):
    global failed
    print(("PASS " if cond else "FAIL ") + name)
    if not cond:
        failed += 1


def refused(fn, *args, **kwargs):
    try:
        fn(*args, **kwargs)
    except m.SecretsError as e:
        return str(e)
    return None


entries = m.list_secrets("")["entries"]
check("list_secrets shows top-level folders", "agent/" in entries and "cluster/" in entries)
check("login went through AppRole", m.bao.login_info["via"] == "approle")

d = m.describe_secret("cluster/coder/coder-workspace-github-pat")
check("cluster secret described by name only", d["injectable"] is False and "fields" not in d and d["current_version"] == 1)
d = m.describe_secret("agent/github")
check("agent secret shows field names", d["injectable"] is True and d["fields"] == ["token"] and d["command_rules"] == "none (all commands allowed)")
check("locked secret shows its command rules", m.describe_secret("agent/locked")["command_rules"] == ["*", "!printenv"])
check("secret_exists true/false", m.secret_exists("agent/github", "token") and not m.secret_exists("agent/nope"))
real_addr = m.bao.addr
m.bao.addr = "http://127.0.0.1:1"
check("secret_exists: an unreachable OpenBao is an error, not False", refused(m.secret_exists, "agent/github") is not None)
m.bao.addr = real_addr
check("check_access", m.check_access("agent/github")["injectable"] and not m.check_access("cluster/x")["injectable"])

r = m.run_with_secret(
    ["sh", "-c", 'echo "raw:$GH"; printf %s "$GH" | base64; printf %s "$GH" | od -An -v -tx1 | tr -d " \\n"; echo; echo url:$(printf %s "$GH" | jq -sRr @uri 2>/dev/null)'],
    env={"GH": "agent/github#token"},
)
out = r["stdout"] + r["stderr"]
b64 = base64.b64encode(GH.encode()).decode()
check("command ran", r["exit_code"] == 0 and r["timed_out"] is False)
check("raw value masked", GH not in out and "raw:***" in out)
check("base64 value masked", b64 not in out and b64.rstrip("=") not in out)
check("hex value masked", GH.encode().hex() not in out)

where = os.path.join(tempfile.mkdtemp(prefix="wsm-where-"), "where")
r = m.run_with_secret(["sh", "-c", f'cat "$SECRET_FILE_KEY"; ls -l "$SECRET_FILE_KEY" | cut -c1-10; echo "$SECRET_FILE_KEY" > {where}'], files={"KEY": "agent/key#pem"})
check("file secret masked, line by line too", "line-one-of-the-key" not in r["stdout"] and "line-two-of-the-key" not in r["stdout"])
check("file secret written 0600", "-rw-------" in r["stdout"])
check("file secret deleted afterwards", not os.path.exists(open(where).read().strip()))
check("no workshop-secrets temp dirs left", not glob.glob(os.path.join(tempfile.gettempdir(), "workshop-secrets-*")))

r = m.run_with_secret(["sh", "-c", 'echo "[$GITHUB_TOKEN]"'], env={"X": "agent/github#token"})
check("agent's own env vars are not inherited", r["stdout"].strip() == "[]")

msg = refused(m.run_with_secret, ["printenv"], env={"T": "cluster/coder/coder-workspace-github-pat#token"})
check("non-agent secret refused", msg is not None and "only secret/agent" in msg)
msg = refused(m.run_with_secret, ["sh", "-c", "true"], env={"T": "agent/locked#token"})
check("per-secret rules enforced (*, !printenv)", msg is not None and "excluded" in msg and "rule '*'" in msg)
r = m.run_with_secret(["printenv", "T"], env={"T": "agent/locked#token"})
check("allowed command works and is masked", r["exit_code"] == 0 and r["stdout"].strip() == "***")
msg = refused(m.run_with_secret, ["true"], env={"T": "agent/short#v"})
check("too-short secret refused", msg is not None and "shorter than" in msg)
check("bad ref refused", refused(m.run_with_secret, ["true"], env={"T": "agent/github"}) is not None)
check("bad var name refused", refused(m.run_with_secret, ["true"], env={"1X": "agent/github#token"}) is not None)
check("missing command reported", "Command not found" in (refused(m.run_with_secret, ["no-such-cmd-xyz"]) or ""))

# gitignore-style command rules.
R = m.parse_rules
check("rules: comments, blanks, commas, negation", R("# c\n\nsh, !git\n  bash  \n") == [(True, "sh"), (False, "git"), (True, "bash")])
check("rules: a comment containing commas yields no rules", R("# a, b, !c\n#x,y") == [])
check("rules: the shipped commands.rules parses to nothing (all allowed)", R((SRC / "commands.rules").read_text()) == [])
check("rules: none means allowed", m.command_excluded("sh", []) is None)
check("rules: plain pattern excludes", m.command_excluded("sh", R("sh")) == "sh")
check("rules: full path caught by a name rule", m.command_excluded("/bin/sh", R("sh")) == "sh")
real = os.path.basename(os.path.realpath("/bin/sh"))
check(f"rules: real binary behind a symlink is checked (sh -> {real})", real == "sh" or m.command_excluded("sh", R(real)) == real)
check("rules: glob", m.command_excluded("python3.11", R("python*")) == "python*")
check("rules: ! re-includes, last match wins", m.command_excluded("git", R("*\n!git")) is None and m.command_excluded("curl", R("*\n!git")) == "*")
check("rules: later exclude beats earlier include", m.command_excluded("git", R("!git\ngit")) == "git")
check("rules: pattern with / matches the full path", m.command_excluded("/usr/bin/printenv", R("/usr/bin/*")) == "/usr/bin/*" and m.command_excluded("/usr/bin/printenv", R("/opt/*")) is None)

rules_file = tempfile.NamedTemporaryFile("w", suffix=".rules", delete=False)
rules_file.write("# global\nsh\ndash\n")
rules_file.close()
m.COMMAND_RULES_FILE = Path(rules_file.name)
msg = refused(m.run_with_secret, ["sh", "-c", "true"], env={"G": "agent/github#token"})
check("global commands.rules excludes sh for every secret", msg is not None and "excluded" in msg)
r = m.run_with_secret(["printenv", "G"], env={"G": "agent/github#token"})
check("commands not in the global rules still run", r["exit_code"] == 0 and r["stdout"].strip() == "***")
check("describe_secret shows global + per-secret rules in order", m.describe_secret("agent/locked")["command_rules"] == ["sh", "dash", "*", "!printenv"])
m.COMMAND_RULES_FILE = Path("/nonexistent/commands.rules")
os.unlink(rules_file.name)
t = time.monotonic()
r = m.run_with_secret(["sleep", "30"], timeout_s=1)
check("timeout kills the command", r["timed_out"] is True and time.monotonic() - t < 10)

audit = open(m.AUDIT_LOG).read()
check("audit log written", '"tool": "run_with_secret"' in audit and "agent/github#token" in audit)
check("audit log holds no values", GH not in audit and "line-one-of-the-key" not in audit)


async def via_protocol():
    ok = await m.server.call_tool("run_with_secret", {"command": ["printenv", "G"], "env": {"G": "agent/github#token"}})
    try:
        await m.server.call_tool("run_with_secret", {"command": ["true"], "env": {"G": "cluster/x#y"}})
        bad = None
    except Exception as e:  # the protocol layer turns this into an is_error result
        bad = e
    return ok, bad


ok, bad = asyncio.run(via_protocol())
text = json.dumps(ok.model_dump(mode="json"))
check("protocol result has the value masked", GH not in text and "***" in text and not ok.is_error)
check("protocol refusal is a user-facing ToolError (message reaches the model)", type(bad).__name__ == "ToolError" and "only secret/agent" in str(bad))
check("no tool result contains a value anywhere", GH not in text and urllib.parse.quote(GH) not in text)


# Started the way the agents start it (.mcp.json / .github/mcp.json): a real MCP client over stdio.
async def via_stdio():
    from mcp import ClientSession
    from mcp.client.stdio import StdioServerParameters, stdio_client

    params = StdioServerParameters(
        command=sys.executable,
        args=[str(SRC / "workshop_secrets_mcp.py")],
        env={
            "WORKSHOP_MCP_DIR": os.environ["WORKSHOP_MCP_DIR"],
            "BAO_ADDR": os.environ["BAO_ADDR"],
            "WORKSHOP_MCP_K8S_TOKEN": os.environ["WORKSHOP_MCP_K8S_TOKEN"],
            "PATH": os.environ["PATH"],
        },
    )
    async with stdio_client(params) as (read, write):
        async with ClientSession(read, write) as session:
            await session.initialize()
            names = sorted(t.name for t in (await session.list_tools()).tools)
            r = await session.call_tool("run_with_secret", {"command": ["printenv", "G"], "env": {"G": "agent/github#token"}})
            bad = await session.call_tool("run_with_secret", {"command": ["true"], "env": {"G": "cluster/x#y"}})
            return names, json.dumps(r.model_dump(mode="json")), bad.is_error, json.dumps(bad.model_dump(mode="json"))


names, rtext, bad_error, btext = asyncio.run(via_stdio())
check(f"stdio server lists its tools {names}", names == ["check_access", "describe_secret", "list_secrets", "run_with_secret", "secret_exists"])
check("stdio run_with_secret masks the value", "ghp_test_value" not in rtext and "***" in rtext)
check("stdio refusal arrives as is_error with its reason", bad_error and "only secret/agent" in btext)

sys.exit(1 if failed else 0)
