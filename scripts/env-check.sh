#!/usr/bin/env bash
# Host capability check for LineageOS Pixel 4 (flame) builds / flashing.
set -euo pipefail

RED=$'\033[0;31m'
YEL=$'\033[0;33m'
GRN=$'\033[0;32m'
NC=$'\033[0m'

pass=0
warn=0
fail=0

ok()   { echo "${GRN}[OK]${NC}    $*"; pass=$((pass + 1)); }
warn() { echo "${YEL}[WARN]${NC}  $*"; warn=$((warn + 1)); }
bad()  { echo "${RED}[FAIL]${NC}  $*"; fail=$((fail + 1)); }

echo "=== palaGear / map device environment check ==="
echo "date: $(date -u +%Y-%m-%dT%H:%MZ)"
echo

OS="$(uname -s)"
ARCH="$(uname -m)"
echo "OS:   $OS $ARCH"

if [[ "$OS" == "Linux" ]]; then
  ok "Linux host (required for Lineage source build)"
  if [[ -f /etc/os-release ]]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    echo "      distro: ${PRETTY_NAME:-unknown}"
  fi
elif [[ "$OS" == "Darwin" ]]; then
  warn "macOS detected — can flash/test with adb/fastboot, cannot build Lineage natively"
  echo "      Use Ubuntu 22.04 (native, spare machine, or large Linux VM) for brunch flame"
else
  bad "Unsupported OS: $OS"
fi

# RAM
if [[ "$OS" == "Darwin" ]]; then
  RAM_GB=$(( $(sysctl -n hw.memsize) / 1024 / 1024 / 1024 ))
elif [[ -r /proc/meminfo ]]; then
  RAM_GB=$(( $(awk '/MemTotal/ {print $2}' /proc/meminfo) / 1024 / 1024 ))
else
  RAM_GB=0
fi
echo "RAM:  ${RAM_GB} GB"
if (( RAM_GB >= 32 )); then
  ok "RAM >= 32 GB (comfortable for parallel builds)"
elif (( RAM_GB >= 16 )); then
  warn "RAM ${RAM_GB} GB — builds work but use fewer -j jobs"
elif (( RAM_GB >= 8 )); then
  bad "RAM ${RAM_GB} GB — below practical minimum (16 GB+) for Lineage builds"
else
  bad "Could not determine RAM or RAM too low"
fi

# Disk free on HOME or / 
DISK_PATH="${HOME}"
AVAIL_GB=$(df -g "$DISK_PATH" 2>/dev/null | awk 'NR==2 {print $4}')
if [[ -z "${AVAIL_GB:-}" ]]; then
  AVAIL_KB=$(df -k "$DISK_PATH" | awk 'NR==2 {print $4}')
  AVAIL_GB=$(( AVAIL_KB / 1024 / 1024 ))
fi
echo "Disk free ($DISK_PATH): ${AVAIL_GB} GB"
if (( AVAIL_GB >= 350 )); then
  ok "Disk free >= 350 GB"
elif (( AVAIL_GB >= 200 )); then
  warn "Disk free ${AVAIL_GB} GB — tight; aim for 350+ GB for source + out/"
else
  bad "Disk free ${AVAIL_GB} GB — need ~300–400 GB for Lineage tree + out/"
fi

echo
echo "--- tools ---"

need_cmd() {
  local c="$1"
  if command -v "$c" >/dev/null 2>&1; then
    ok "$c: $(command -v "$c")"
  else
    bad "$c not found"
  fi
}

need_cmd adb || true
need_cmd fastboot || true

if [[ "$OS" == "Linux" ]]; then
  need_cmd repo || true
  need_cmd git || true
  need_cmd python3 || true
  if command -v java >/dev/null 2>&1; then
    ok "java: $(java -version 2>&1 | head -1)"
  else
    bad "java not found (need JDK 17 for lineage-21)"
  fi
else
  if command -v repo >/dev/null 2>&1; then
    ok "repo present (unused for native macOS builds)"
  else
    warn "repo not installed (only needed on Linux build host)"
  fi
fi

echo
echo "--- device ---"
if command -v adb >/dev/null 2>&1; then
  adb start-server >/dev/null 2>&1 || true
  DEVICES=$(adb devices | awk 'NR>1 && $2=="device" {print $1}')
  FB=$(fastboot devices 2>/dev/null | awk '{print $1}')
  if [[ -n "$DEVICES" ]]; then
    ok "adb device(s): $DEVICES"
    adb shell getprop ro.product.device 2>/dev/null | awk '{print "      ro.product.device="$0}' || true
    adb shell getprop ro.bootloader 2>/dev/null | awk '{print "      ro.bootloader="$0}' || true
  else
    warn "no device in adb 'device' state (unlock USB debugging / authorize PC)"
  fi
  if [[ -n "$FB" ]]; then
    ok "fastboot device(s): $FB"
  else
    warn "no device in fastboot (OK if phone is booted normally)"
  fi
else
  bad "adb missing — cannot probe device"
fi

echo
echo "=== summary: ${pass} ok, ${warn} warn, ${fail} fail ==="
if [[ "$OS" != "Linux" ]] || (( AVAIL_GB < 200 )) || (( RAM_GB < 16 )); then
  echo
  echo "This machine cannot run a full LineageOS build."
  echo "Next: Ubuntu 22.04 host with 16GB+ RAM and 350GB+ free disk,"
  echo "then:  ./scripts/linux-setup.sh && ./scripts/sync-lineage.sh"
  exit 2
fi
exit 0
