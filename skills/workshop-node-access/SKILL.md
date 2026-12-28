---
name: workshop-node-access
description: How to get onto the-workshop's nodes from a Coder workspace or the workstation - SSH keys from OpenBao, the node DSC tasks, cleanup, and testing node scripts without Docker. Use before saying a node is unreachable, and whenever work needs SSH, sudo or task nodes:* on a node.
metadata:
  version: "1.0.1"
  tier: primitive
---

# Workshop node access

The nodes are reachable from a Coder workspace. Never report them unreachable
until you have tried the steps below. The source of truth is the-workshop's
`docs/server-setup.md` "SSH access" and "Privileged operations", and
`infrastructure/nodes/dsc/README.md`. When they disagree with this skill, they
win: say so and raise friction.

## Facts

This skill is public, so it holds no addresses, account names or secret
locations. Before you start, read them in the-workshop's clone (Coder:
`/workspaces/the-workshop`):

| You need | Read |
|---|---|
| The nodes and their addresses, the login user, each key's OpenBao path and key file | `docs/server-setup.md` "SSH access" |
| How root works on a node, and the one-time setup of a new or reinstalled node | `docs/server-setup.md` "Privileged operations" |
| The node DSC tasks | `infrastructure/nodes/dsc/README.md` |

If you cannot read them, or a value is not there, say so and ask the operator.
Do not guess it.

- The keys are never stored on disk between uses. Only the operator's OpenBao
  login can read them. Do not try with the workspace's own login.
- The operator's terminal and the agent share the workspace user. Once the
  operator has pulled the keys, the agent can run `ssh` and `task nodes:*`
  itself.

## Steps

Hand the operator a copy-paste, with the values filled in from the docs, to run
from the-workshop's clone. Skip the `eval` line if their OpenBao login is still
active.

```sh
eval "$(task secrets:login:env BAO_USER=<their OpenBao user>)"
# one line per node
task secrets:get SECRET=<secret path> FIELD=private_key OUT=<key file>
```

Then do the work, for example:

- `ssh -i <key file> <user>@<address> true`, to check access.
- `task nodes:dsc:get`, `task nodes:dsc:test`, `task nodes:dsc:apply`.
  The apply runs one node at a time. Afterwards check
  `kubectl -n kube-system get lease plndr-cp-lock -o jsonpath='{.spec.holderIdentity}'`,
  which should name a control-plane node.
- A new or reinstalled node needs a one-time setup first: follow "Privileged
  operations", then run `task nodes:dsc:apply`.

Always end with the cleanup, even after a failure:

```sh
rm -f <every key file you wrote>
```

## Reading DSC results

DSC prints YAML to a terminal but JSON when redirected to a file. Count passes
with `grep -o '"inDesiredState":true' <file> | wc -l` (4 is all green). Lines
logged at `ERROR` (apt, debconf, needrestart) are only stderr. Only
`hadErrors: true` or a non-zero exit is a failure.

## Testing node scripts

The Coder workspace has no Docker daemon and cannot create namespaces. Never
run a test that changes `/etc` on the shared workspace. Run it as a throwaway
pod instead, with the files piped in:

```sh
tar -cz <files> | kubectl -n coder run <name> --rm -i --quiet --restart=Never \
  --image=debian:13 --command -- bash -c 'mkdir -p /repo && tar -xz -C /repo && bash /repo/<test.sh>'
```

## Never

- Print, paste or commit a private key, or leave one in `~/.ssh` after the work.
- Copy addresses, account names or secret locations from the-workshop into
  this skill or anything else public.
- Ask for the workspace to be granted read access to the keys. That is a
  policy change for the operator, not a workaround.
- Get root through a privileged debug pod to skip these steps.
