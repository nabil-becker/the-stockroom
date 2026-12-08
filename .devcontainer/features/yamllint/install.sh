#!/usr/bin/env bash
# yamllint without pipx: ghcr.io/devcontainers-extra/features/yamllint installs the latest pipx at
# build time, and pipx 1.19.3 fails under Envbuilder (Coder) with "Cannot save pipx metadata ...
# Another account can change /usr/local/py-utils/venvs", which fails the whole workspace build.
# Debian's yamllint is older than the collection's pin, so a venv on the distro python3 installs
# the exact version instead. Envbuilder runs local Features before every published one and
# ignores installsAfter, so this relies on nothing but the base image and apt.
set -euo pipefail

VERSION="${VERSION:-1.38.0}"
PREFIX=/usr/local/share/yamllint

if ! python3 -m venv --help >/dev/null 2>&1 || ! python3 -c 'import ensurepip' >/dev/null 2>&1; then
  apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends python3 python3-venv
  rm -rf /var/lib/apt/lists/*
fi

rm -rf "$PREFIX"
python3 -m venv "$PREFIX"
"$PREFIX/bin/pip" install --no-cache-dir --disable-pip-version-check -q "yamllint==${VERSION}"
ln -sf "$PREFIX/bin/yamllint" /usr/local/bin/yamllint
yamllint --version
