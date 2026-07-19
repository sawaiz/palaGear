#!/usr/bin/env bash
# Unlock Pixel bootloader. WIPES ALL USER DATA.
set -euo pipefail
export PATH="/opt/homebrew/bin:${PATH}"

echo "WARNING: This will WIPE the device."
echo "Ensure OEM unlocking is enabled in Developer options."
read -r -p "Type UNLOCK to continue: " ans
if [[ "$ans" != "UNLOCK" ]]; then
  echo "aborted"
  exit 1
fi

if adb get-state 2>/dev/null | grep -q device; then
  echo "==> rebooting to bootloader"
  adb reboot bootloader
  sleep 3
fi

if ! fastboot devices | grep -q .; then
  echo "error: no fastboot device — hold Vol Down + Power to enter bootloader"
  exit 1
fi

echo "==> unlocking"
fastboot flashing unlock
echo
echo "Confirm unlock on the phone (Vol + Power)."
echo "When done, device will factory reset. Re-enable USB debugging after setup."
