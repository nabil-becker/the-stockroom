#!/usr/bin/env python3
"""A stand-in for the bao CLI, for test_login.py only. Called as: fake_bao.py <config dir> <bao args...>.

The config dir holds config.json (what each login does) and gets calls.log (one JSON line per call:
the arguments and the BAO_TOKEN the call carried). A failing login writes the JWT or secret_id it
was given to stderr, as bait: the server must never repeat bao's output.
"""
import json
import os
import sys

cfg_dir, args = sys.argv[1], sys.argv[2:]
cfg = json.load(open(os.path.join(cfg_dir, "config.json")))
with open(os.path.join(cfg_dir, "calls.log"), "a") as log:
    log.write(json.dumps({"args": args, "token": os.environ.get("BAO_TOKEN")}) + "\n")

kv = dict(a.split("=", 1) for a in args if "=" in a and not a.startswith("-"))


def read_at(value):
    return open(value[1:]).read().strip()


def auth(token, policies):
    print(json.dumps({"auth": {"client_token": token, "policies": policies, "lease_duration": cfg.get("lease", 3600)}}))


if args[0] == "write" and "auth/kubernetes/login" in args:
    jwt = read_at(kv["jwt"])
    if cfg.get("k8s") == "ok" and kv.get("role") == cfg["role"] and jwt == cfg["jwt"]:
        auth(cfg["k8s_token"], ["agent-metadata", "github-agent", "mcp-runner"])
        sys.exit(0)
    sys.stderr.write(f"permission denied for jwt {jwt}\n")
    sys.exit(2)
if args[0] == "write" and "auth/approle/login" in args:
    secret_id = read_at(kv["secret_id"])
    if cfg.get("approle") == "ok":
        auth(cfg["approle_token"], ["agent-metadata", "mcp-runner"])
        sys.exit(0)
    sys.stderr.write(f"invalid secret_id {secret_id}\n")
    sys.exit(2)
if args[0] == "kv" and args[1] == "list":
    if os.environ.get("BAO_TOKEN") in (cfg.get("k8s_token"), cfg.get("approle_token")):
        print(json.dumps(["agent/"]))
        sys.exit(0)
    sys.exit(2)
sys.exit(1)
