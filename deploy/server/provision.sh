#!/usr/bin/env bash
# One-time setup of the Linux server (Ubuntu 24.04, ARM64), run as root: system packages, Node, uv,
# the `summerhunter` service account and its folders. Safe to run again. Nothing here opens a port:
# every service listens on 127.0.0.1 and only Tailscale publishes what must be reachable.
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "run as root (sudo)" >&2; exit 1; }

NODE_VERSION=v22.23.5
UV_VERSION=0.13.13
UV_SHA256=0fde2c32458c8679c6abfd391a99a3c313527d777859ac2331aa9882bff0aa9e   # uv-aarch64-unknown-linux-gnu.tar.gz
NODE_SHA256=2babb9eb5264860d540849f4b064a6fbdebcdc323657d9d382ce23d313fd5e09   # node-$NODE_VERSION-linux-arm64.tar.xz

export DEBIAN_FRONTEND=noninteractive
apt-get update -q
# LaTeX for the CV and letter PDFs, poppler for the page and text checks, sqlite3 for backups.
apt-get install -y -q --no-install-recommends \
  ca-certificates curl xz-utils rsync sqlite3 poppler-utils \
  texlive-latex-base texlive-latex-recommended texlive-latex-extra texlive-fonts-recommended lmodern
# Libraries headless Chromium needs (auto-apply), installed here so root never runs code from the app folder.
apt-get install -y -q --no-install-recommends \
  libnss3 libnspr4 libatk1.0-0t64 libatk-bridge2.0-0t64 libcups2t64 libdrm2 libxkbcommon0 libxcomposite1 \
  libxdamage1 libxfixes3 libxrandr2 libgbm1 libpango-1.0-0 libcairo2 libasound2t64 libatspi2.0-0t64 \
  libxshmfence1 libatomic1 fonts-liberation fonts-noto-color-emoji

# Node (Next.js web app): official tarball, checksum pinned above, unpacked once per version and linked.
if [ ! -x "/opt/node-$NODE_VERSION/bin/node" ]; then
  tarball=$(mktemp --suffix=.tar.xz)
  curl -fsSL -o "$tarball" "https://nodejs.org/dist/$NODE_VERSION/node-$NODE_VERSION-linux-arm64.tar.xz"
  echo "$NODE_SHA256  $tarball" | sha256sum -c -
  install -d -m 0755 "/opt/node-$NODE_VERSION"
  tar -xJf "$tarball" -C "/opt/node-$NODE_VERSION" --strip-components=1 --no-same-owner
  rm -f -- "$tarball"
fi
ln -sfn "/opt/node-$NODE_VERSION" /opt/node
PATH=/opt/node/bin:$PATH /opt/node/bin/corepack enable --install-directory /opt/node/bin pnpm

# uv (Python toolchain): pinned release, checksum pinned, never a script piped into a shell.
if [ "$(/usr/local/bin/uv --version 2>/dev/null | cut -d' ' -f2)" != "$UV_VERSION" ]; then
  archive=$(mktemp --suffix=.tar.gz)
  curl -fsSL -o "$archive" "https://github.com/astral-sh/uv/releases/download/$UV_VERSION/uv-aarch64-unknown-linux-gnu.tar.gz"
  echo "$UV_SHA256  $archive" | sha256sum -c -
  tar -xzf "$archive" -C /usr/local/bin --strip-components=1 --no-same-owner \
    uv-aarch64-unknown-linux-gnu/uv uv-aarch64-unknown-linux-gnu/uvx
  rm -f -- "$archive"
fi

# Service account: no shell, no password, home = /opt/summer-hunter.
if ! id summerhunter >/dev/null 2>&1; then
  useradd --system --home-dir /opt/summer-hunter --shell /usr/sbin/nologin summerhunter
fi
# The top folder, releases and the app link belong to root: the service user cannot swap the code it runs.
install -d -m 0750 -o root -g summerhunter /opt/summer-hunter
install -d -m 0700 -o root -g root /opt/summer-hunter/units
install -d -m 0750 -o root -g summerhunter /opt/summer-hunter/releases
install -d -m 0700 -o summerhunter -g summerhunter /opt/summer-hunter/.cache /opt/summer-hunter/.local
install -d -m 0700 -o summerhunter -g summerhunter /opt/summer-hunter/shared /opt/summer-hunter/data
install -d -m 0700 -o root -g root /var/backups/summer-hunter

timedatectl set-timezone Europe/Paris 2>/dev/null || true
echo "provision: ok"
