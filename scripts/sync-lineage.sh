#!/usr/bin/env bash
# Init + sync LineageOS source for Pixel 4 (flame).
# Linux build host only. Requires ~300GB free.
set -euo pipefail

if [[ "$(uname -s)" != "Linux" ]]; then
  echo "error: sync-lineage.sh must run on Linux"
  exit 1
fi

BRANCH="${LINEAGE_BRANCH:-lineage-21.0}"
TREE="${LINEAGE_DIR:-${HOME}/android/lineage}"
JOBS="${SYNC_JOBS:-$(nproc)}"

if ! command -v repo >/dev/null 2>&1; then
  echo "error: repo not found — run ./scripts/linux-setup.sh first"
  exit 1
fi

echo "Tree:   $TREE"
echo "Branch: $BRANCH"
echo "Jobs:   $JOBS"
mkdir -p "$TREE"
cd "$TREE"

if [[ ! -d .repo ]]; then
  echo "==> repo init"
  repo init -u https://github.com/LineageOS/android.git -b "$BRANCH" --git-lfs
else
  echo "==> .repo already present — skipping init"
fi

echo "==> repo sync (this takes a long time)"
repo sync -c -j"$JOBS" --force-sync --no-clone-bundle --no-tags

echo
echo "Sync complete. Next:"
echo "  cd $TREE"
echo "  source build/envsetup.sh"
echo "  breakfast flame"
echo "  # extract proprietary blobs per Lineage wiki for flame"
echo "  brunch flame"
