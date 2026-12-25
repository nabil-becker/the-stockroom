---
name: workshop-node-access
description: How to get onto the-workshop's nodes (pi-helix, pi-nami, pi-tota, bob-node) as pimin from a Coder workspace or the workstation - SSH keys from OpenBao, passwordless sudo, the node DSC tasks, cleanup, and testing node scripts without Docker. Use before saying a node is unreachable, and whenever work needs SSH, sudo or task nodes:* on a node.
metadata:
  version: "1.0.0"
  tier: primitive
---

# Workshop node access

The nodes are reachable from a Coder workspace. Never report them unreachable
until you have tried the steps below. The source of truth is the-workshop's
`docs/server-setup.md` "SSH access" and "Privileged operations", and
`infrastructure/nodes/dsc/README.md`. When they disagree with this skill, they
win: say so and raise friction.

## Facts

| Node | Address | Key in OpenBao (`secret/`) | Key file |
|---|---|---|---|
| pi-helix | 192.168.4.154 | `operator/ssh/pi-helix` | `~/.ssh/pi-helix` |
| pi-nami | 192.168.4.153 | `operator/ssh/pi-nami` | `~/.ssh/pi-nami` |
| pi-tota | 192.168.4.155 | `operator/ssh/pi-tota` | `~/.ssh/pi-tota` |
| bob-node (k8s `0bobnode`) | 192.168.4.174 | `nodes/bob-ssh` | `~/.ssh/bob-node` |

- The user is `pimin` on every node. It has passwordless sudo, and its
  password is locked, so only a key gets in (nabil-becker/the-workshop#594).
  Node DSC keeps it so.
- The keys are never stored on disk between uses. Only the operator's OpenBao
  login can read them. The workspace's own login can see the keys exist but
  cannot read them.
- The operator's terminal and the agent share the workspace user. Once the
  operator has pulled the keys, the agent can run `ssh` and `task nodes:*`
  itself.

## Steps

Hand the operator this copy-paste, run from the-workshop's clone (Coder:
`/workspaces/the-workshop`). Skip the `eval` line if their OpenBao login is
still active.

```sh
eval "$(task secrets:login:env BAO_USER=nabil)"
for n in pi-helix pi-nami pi-tota; do task secrets:get SECRET=operator/ssh/$n FIELD=private_key OUT=$HOME/.ssh/$n; done
task secrets:get SECRET=nodes/bob-ssh FIELD=private_key OUT=$HOME/.ssh/bob-node
```

Then do the work, for example:

- `ssh -i ~/.ssh/pi-helix pimin@192.168.4.154 'sudo -n true && echo ok'`
- `task nodes:dsc:get`, `task nodes:dsc:test`, `task nodes:dsc:apply`.
  The apply runs one node at a time. Afterwards check
  `kubectl -n kube-system get lease plndr-cp-lock -o jsonpath='{.spec.holderIdentity}'`,
  which should name a Pi.
- A new or reinstalled Pi lacks passwordless sudo. Run
  `task nodes:sudo:bootstrap` once: it asks for that node's password one last
  time and skips nodes that are already set up. Then run `task nodes:dsc:apply`.

Always end with the cleanup, even after a failure:

```sh
rm -f ~/.ssh/pi-helix ~/.ssh/pi-nami ~/.ssh/pi-tota ~/.ssh/bob-node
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
- Ask for the workspace to be granted read access to the keys. That is a
  policy change for the operator, not a workaround.
- Get root through a privileged debug pod to skip these steps.
