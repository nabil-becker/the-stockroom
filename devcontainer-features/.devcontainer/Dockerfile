FROM koalaman/shellcheck:v0.11.0@sha256:61862eba1fcf09a484ebcc6feea46f1782532571a34ed51fedf90dd25f925a8d AS shellcheck
FROM mcr.microsoft.com/devcontainers/base:2-trixie@sha256:41ff7ce12ec45f2704f27a6e091831186ad922ec8112e6339425bfefdf5a70f9
COPY --from=shellcheck /bin/shellcheck /usr/local/bin/shellcheck
# yamllint in its own venv, pinned: ghcr.io/devcontainers-extra/features/yamllint installs the latest
# pipx at build time, and pipx now refuses to run ("Another account can change /usr/local/py-utils").
RUN apt-get update -qq \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends python3-venv \
 && rm -rf /var/lib/apt/lists/* \
 && python3 -m venv /usr/local/share/yamllint \
 && /usr/local/share/yamllint/bin/pip install --no-cache-dir --disable-pip-version-check -q yamllint==1.38.0 \
 && ln -s /usr/local/share/yamllint/bin/yamllint /usr/local/bin/yamllint
