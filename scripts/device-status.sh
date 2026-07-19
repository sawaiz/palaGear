#!/usr/bin/env bash
# Probe connected Pixel via adb or fastboot (works on macOS + Linux).
set -euo pipefail

export PATH="/opt/homebrew/bin:${PATH}"

if ! command -v adb >/dev/null 2>&1; then
  echo "error: adb not found. On macOS: brew install android-platform-tools"
  exit 1
fi

echo "=== adb ==="
adb start-server
adb devices -l
echo

STATE=$(adb get-state 2>/dev/null || echo "none")
if [[ "$STATE" == "device" ]]; then
  echo "product.device : $(adb shell getprop ro.product.device | tr -d '\r')"
  echo "model         : $(adb shell getprop ro.product.model | tr -d '\r')"
  echo "fingerprint   : $(adb shell getprop ro.build.fingerprint | tr -d '\r')"
  echo "bootloader    : $(adb shell getprop ro.bootloader | tr -d '\r')"
  echo "serialno      : $(adb shell getprop ro.serialno | tr -d '\r')"
  echo "usb debugging : on"
  DEV=$(adb shell getprop ro.product.device | tr -d '\r')
  if [[ "$DEV" == "flame" ]]; then
    echo "codename      : flame (Pixel 4) — correct for this project"
  elif [[ "$DEV" == "coral" ]]; then
    echo "codename      : coral (Pixel 4 XL) — different device tree"
  else
    echo "codename      : $DEV (expected flame for Pixel 4)"
  fi
elif [[ "$STATE" == "recovery" ]]; then
  echo "device is in recovery"
else
  echo "no authorized adb device"
  echo "  1. Enable Developer options + USB debugging"
  echo "  2. Plug USB cable, accept RSA prompt on phone"
fi

echo
echo "=== fastboot ==="
fastboot devices || true
if fastboot devices 2>/dev/null | grep -q .; then
  echo "product: $(fastboot getvar product 2>&1 | head -1)"
  echo "unlocked: $(fastboot getvar unlocked 2>&1 | head -1)"
fi
