#!/usr/bin/env bash
# Install LineageOS build dependencies on Ubuntu 22.04+.
# Run on the Linux build host only.
set -euo pipefail

if [[ "$(uname -s)" != "Linux" ]]; then
  echo "error: linux-setup.sh must run on Linux (got $(uname -s))"
  exit 1
fi

if [[ "${EUID}" -eq 0 ]]; then
  echo "error: run as a normal user (script will sudo as needed)"
  exit 1
fi

echo "==> apt packages"
sudo apt update
sudo apt install -y \
  bc bison build-essential ccache curl flex g++-multilib gcc-multilib \
  git git-lfs gnupg gperf imagemagick lib32ncurses5-dev lib32readline-dev \
  lib32z1-dev libelf-dev liblz4-tool libncurses5 libncurses5-dev \
  libsdl1.2-dev libssl-dev libxml2 libxml2-utils lzop pngcrush \
  rsync schedtool squashfs-tools xsltproc zip zlib1g-dev \
  python3 python-is-python3 openjdk-17-jdk adb fastboot wget

if ! command -v repo >/dev/null 2>&1; then
  echo "==> installing Google repo tool to ~/bin"
  mkdir -p "${HOME}/bin"
  curl -fsSL https://storage.googleapis.com/git-repo-downloads/repo -o "${HOME}/bin/repo"
  chmod a+x "${HOME}/bin/repo"
  # shellcheck disable=SC2016
  grep -q 'export PATH="$HOME/bin:$PATH"' "${HOME}/.bashrc" 2>/dev/null \
    || echo 'export PATH="$HOME/bin:$PATH"' >> "${HOME}/.bashrc"
  export PATH="${HOME}/bin:${PATH}"
fi

echo "==> ccache (50G)"
if ! grep -q USE_CCACHE "${HOME}/.bashrc" 2>/dev/null; then
  {
    echo 'export USE_CCACHE=1'
    echo 'export CCACHE_EXEC=/usr/bin/ccache'
    echo 'export CCACHE_DIR=$HOME/.ccache'
  } >> "${HOME}/.bashrc"
fi
export USE_CCACHE=1
export CCACHE_EXEC=/usr/bin/ccache
export CCACHE_DIR="${HOME}/.ccache"
ccache -M 50G || true

echo "==> git identity check"
if ! git config --global user.email >/dev/null 2>&1; then
  echo "warning: set git user before repo sync:"
  echo '  git config --global user.email "you@example.com"'
  echo '  git config --global user.name "Your Name"'
fi

echo
echo "Done. Open a new shell (or source ~/.bashrc), then run:"
echo "  ./scripts/sync-lineage.sh"
