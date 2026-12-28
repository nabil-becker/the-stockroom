#!/usr/bin/env bash
# The browser Feature (NOTES.md): a headless browser and the Mermaid CLI.
#   /opt/browser/node/                     private Node.js, never on PATH
#   /opt/browser/app/                      package.json, package-lock.json and node_modules
#                                          (@mermaid-js/mermaid-cli and puppeteer)
#   /opt/browser/chrome-headless-shell/    Chrome for Testing's chrome-headless-shell
#   /usr/local/bin/chrome-headless-shell   wrapper: adds --no-sandbox only when Chrome cannot sandbox
#   /usr/local/bin/mmdc                    wrapper: the Mermaid CLI on the private Node.js
# Options arrive as upper-cased environment variables: VERSION, NODEVERSION.
# Verification: Node.js against nodejs.org's SHASUMS256.txt; the browser zip against
# chrome-headless-shell.sha256 in this folder (Chrome for Testing publishes no checksums);
# the npm packages against package-lock.json's integrity hashes (npm ci), for the locked version.
# DESTDIR (tests only) installs under another root, as a user, and skips apt.
set -euo pipefail

feature_dir="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=src/browser/dcf-curl.sh
. "$feature_dir/dcf-curl.sh"

VERSION="${VERSION:-12.2.0}"
NODEVERSION="${NODEVERSION:-24.21.0}"
DESTDIR="${DESTDIR:-}"
# The browser version is the one the locked puppeteer pins (puppeteer-core's revisions.js);
# change both together, with the new sums in chrome-headless-shell.sha256.
chrome_version="158.0.8127.88"
prefix="$DESTDIR/opt/browser"
bindir="$DESTDIR/usr/local/bin"

die() { echo "browser: $*" >&2; exit 1; }

if [ -z "$DESTDIR" ] && [ "$(id -u)" -ne 0 ]; then
  die "install.sh must run as root (the devcontainer Feature lifecycle does this)."
fi
[[ "$VERSION" = latest || "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "version '$VERSION' is not x.y.z or latest."
[[ "$NODEVERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "nodeVersion '$NODEVERSION' is not x.y.z."

case "$(uname -m)" in
  x86_64 | amd64) node_arch=x64 chrome_platform=linux64 ;;
  aarch64 | arm64) node_arch=arm64 chrome_platform=linux-arm64 ;;
  *) die "unsupported architecture $(uname -m)" ;;
esac

# ------------------------------------------------------ system packages ----
# Chrome's libraries (its deb.deps, less the desktop-only ones) and fonts for text in diagrams.
# Debian trixie and Ubuntu noble renamed some of them with a t64 suffix: take whichever exists.
if [ -z "$DESTDIR" ]; then
  if ! command -v apt-get >/dev/null 2>&1; then
    die "no apt-get: install Chrome's libraries (see NOTES.md) and curl, unzip, xz-utils yourself."
  fi
  apt-get update -qq
  pkgs=(ca-certificates curl unzip xz-utils util-linux fonts-liberation
    libnss3 libnspr4 libdbus-1-3 libxcomposite1 libxdamage1 libxfixes3 libxrandr2 libgbm1
    libxkbcommon0 libx11-6 libxcb1 libxext6 libexpat1 libudev1 libdrm2 libpango-1.0-0 libcairo2)
  for p in libasound2 libatk1.0-0 libatk-bridge2.0-0 libatspi2.0-0 libglib2.0-0 libcups2; do
    if apt-cache show "${p}t64" >/dev/null 2>&1; then pkgs+=("${p}t64"); else pkgs+=("$p"); fi
  done
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends "${pkgs[@]}"
  rm -rf /var/lib/apt/lists/*
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
rm -rf "$prefix"
mkdir -p "$prefix" "$bindir"

# -------------------------------------------------------------- Node.js ----
node_dist="node-v${NODEVERSION}-linux-${node_arch}"
echo "browser: downloading Node.js v${NODEVERSION} (${node_dist}.tar.xz)..."
dcf_curl -fsSL -o "$tmp/$node_dist.tar.xz" "https://nodejs.org/dist/v${NODEVERSION}/$node_dist.tar.xz"
dcf_curl -fsSL -o "$tmp/SHASUMS256.txt" "https://nodejs.org/dist/v${NODEVERSION}/SHASUMS256.txt"
(cd "$tmp" && grep -E "  ${node_dist}\.tar\.xz\$" SHASUMS256.txt | sha256sum -c -)
tar -xJf "$tmp/$node_dist.tar.xz" -C "$tmp"
mv "$tmp/$node_dist" "$prefix/node"

# ------------------------------------------------------------- browser ----
chrome_asset="chrome-headless-shell-${chrome_platform}.zip"
chrome_key="${chrome_version}/${chrome_platform}/${chrome_asset}"
expected="$(awk -v k="$chrome_key" '$2 == k { print $1 }' "$feature_dir/chrome-headless-shell.sha256")"
[ -n "$expected" ] || die "no SHA-256 for $chrome_key in chrome-headless-shell.sha256"
echo "browser: downloading chrome-headless-shell ${chrome_version} (${chrome_platform})..."
dcf_curl -fsSL -o "$tmp/$chrome_asset" "https://storage.googleapis.com/chrome-for-testing-public/${chrome_key}"
echo "$expected  $tmp/$chrome_asset" | sha256sum -c -
unzip -q "$tmp/$chrome_asset" -d "$tmp/chrome"
mv "$tmp/chrome/chrome-headless-shell-${chrome_platform}" "$prefix/chrome-headless-shell"

# ---------------------------------------------------------- Mermaid CLI ----
# --ignore-scripts: puppeteer's postinstall would download a second, unchecked browser.
mkdir -p "$prefix/app"
npm_env=(env "PATH=$prefix/node/bin:$PATH" "npm_config_cache=$tmp/npm" npm_config_update_notifier=false PUPPETEER_SKIP_DOWNLOAD=1)
npm_flags=(--ignore-scripts --omit=dev --no-audit --no-fund --loglevel=error)
locked="$(sed -nE 's/.*"@mermaid-js\/mermaid-cli": *"([^"]+)".*/\1/p' "$feature_dir/package.json")"
if [ "$VERSION" = "$locked" ]; then
  install -m 0644 "$feature_dir/package.json" "$feature_dir/package-lock.json" "$prefix/app/"
  echo "browser: installing @mermaid-js/mermaid-cli ${VERSION} with npm ci from the lockfile..."
  (cd "$prefix/app" && "${npm_env[@]}" npm ci "${npm_flags[@]}")
else
  puppeteer="$(sed -nE 's/.*"puppeteer": *"([^"]+)".*/\1/p' "$feature_dir/package.json")"
  echo "browser: installing @mermaid-js/mermaid-cli ${VERSION} with npm install; not the locked ${locked}, so not checked against the lockfile."
  printf '{\n  "private": true,\n  "dependencies": {}\n}\n' > "$prefix/app/package.json"
  (cd "$prefix/app" && "${npm_env[@]}" npm install "${npm_flags[@]}" --save-exact \
    "@mermaid-js/mermaid-cli@${VERSION}" "puppeteer@${puppeteer}")
fi
cli="$prefix/app/node_modules/@mermaid-js/mermaid-cli/src/cli.js"
[ -f "$cli" ] || die "expected $cli after npm"
# npm, corepack and the C headers are needed only to install: about 85 MB less in the image.
rm -rf "$prefix/node/include" "$prefix/node/share" "$prefix/node/lib/node_modules" \
  "$prefix/node/bin/npm" "$prefix/node/bin/npx" "$prefix/node/bin/corepack"

# ------------------------------------------------------------ wrappers ----
# Chrome's own sandbox needs user, PID and network namespaces. The default seccomp profile
# of Docker and many Kubernetes runtimes refuses them to an unprivileged user, and Chrome
# then exits with "No usable sandbox". So the wrapper tries the namespaces first and adds
# --no-sandbox only when they are refused, or when running as root (Chrome refuses root
# without it).
cat > "$bindir/chrome-headless-shell" <<EOF
#!/bin/sh
# chrome-headless-shell ${chrome_version}, installed by the browser Feature.
bin="$prefix/chrome-headless-shell/chrome-headless-shell"
if [ "\$(id -u)" -ne 0 ] && unshare --user --map-root-user --pid --net --fork true >/dev/null 2>&1; then
  exec "\$bin" "\$@"
fi
exec "\$bin" --no-sandbox "\$@"
EOF
# The npm bin shim uses `#!/usr/bin/env node`, which would need node on PATH.
cat > "$bindir/mmdc" <<EOF
#!/bin/sh
# The Mermaid CLI on its private Node.js, installed by the browser Feature.
PUPPETEER_EXECUTABLE_PATH="\${PUPPETEER_EXECUTABLE_PATH:-$bindir/chrome-headless-shell}"
export PUPPETEER_EXECUTABLE_PATH
exec "$prefix/node/bin/node" "$cli" "\$@"
EOF
chmod 0755 "$bindir/chrome-headless-shell" "$bindir/mmdc"
[ -z "$DESTDIR" ] && chmod -R a+rX "$prefix"

"$bindir/chrome-headless-shell" --version
echo "browser: mmdc $("$bindir/mmdc" --version)"

# ---------------------------------------------------- Feature Taskfile ----
# Drop this Feature's taskfile.yml where the go-task Feature's registry picks
# it up (namespace = Feature id), and refresh the registry if go-task is
# already installed; otherwise go-task refreshes it when it installs. See
# the go-task Feature README for the one-line root Taskfile include.
if [ "${INSTALLTASKFILE:-true}" = "true" ]; then
  includes_d="$DESTDIR/usr/local/share/go-task/includes.d"
  mkdir -p "$includes_d"
  install -m 0644 "$(cd "$(dirname "$0")" && pwd)/taskfile.yml" "$includes_d/browser.yml"
  if [ -z "$DESTDIR" ] && command -v task-features-registry >/dev/null 2>&1; then task-features-registry; fi
fi
