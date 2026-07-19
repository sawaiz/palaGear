# Minimal LineageOS Map Device — Pixel 4 (flame)

A lean, single-purpose custom OS for the **Google Pixel 4 (`flame`)** that boots straight into a full-screen map app. Everything non-essential for GPS and navigation is stripped: no Dialer, Messages, Browser, Camera, or telemetry. The goal is maximum battery life, minimal RAM/CPU use, and a kiosk-style locked UI.

**Preferred map app:** [OsmAnd](https://osmand.net/) (offline OpenStreetMap + navigation). Google Maps is an optional alternative if you accept a larger GApps footprint.

---

## Table of contents

1. [Hardware & prerequisites](#1-hardware--prerequisites)
2. [Risks & recovery](#2-risks--recovery)
3. [Build environment setup](#3-build-environment-setup)
4. [Source init (LineageOS + flame)](#4-source-init-lineageos--flame)
5. [Minimal manifest & package set](#5-minimal-manifest--package-set)
6. [Debloating](#6-debloating)
7. [Preload OsmAnd as a system app](#7-preload-osmand-as-a-system-app)
8. [Kiosk mode (boot-to-map)](#8-kiosk-mode-boot-to-map)
9. [Power, location & performance props](#9-power-location--performance-props)
10. [Build](#10-build)
11. [Flash](#11-flash)
12. [Post-flash validation](#12-post-flash-validation)
13. [Iteration checklist](#13-iteration-checklist)
14. [Project layout (this repo)](#14-project-layout-this-repo)
15. [License & credits](#15-license--credits)

---

## 1. Hardware & prerequisites

| Item | Requirement |
|------|-------------|
| Device | Pixel 4 codename **`flame`** |
| Bootloader | **Unlocked** (Settings → About → tap Build number 7× → Developer options → OEM unlocking) |
| Host OS | **Ubuntu 22.04 LTS** (or similar; Lineage build docs target Debian/Ubuntu) |
| Disk | **~300–400 GB** free (source + out/) |
| RAM | **16 GB+** recommended (32 GB ideal for parallel builds) |
| Tools | `repo`, `adb`, `fastboot`, Android build packages |

### Unlock bootloader (one-time, wipes data)

```bash
# Boot to bootloader
adb reboot bootloader

# Unlock (THIS WIPES USER DATA)
fastboot flashing unlock
# Confirm on-device with volume + power

# Optional: unlock critical partitions if needed for custom images
# fastboot flashing unlock_critical
```

After unlock, re-enable USB debugging once the device boots (or after first successful flash).

---

## 2. Risks & recovery

- **Unlocking and flashing wipe userdata.** Back up anything you care about first.
- Keep **stock factory images** for Pixel 4 ready:  
  [Google factory images](https://developers.google.com/android/images) → Pixel 4.
- Keep a known-good **Lineage recovery** or stock boot/recovery for unbricking via `fastboot`.
- If the device boots to a black screen or bootloop: hold **Volume Down + Power** → bootloader → reflash or restore factory image.

```bash
# Restore stock (example; use the exact image you downloaded)
unzip flame-*.zip
./flash-all.sh   # from Google's package; wipes device
```

---

## 3. Build environment setup

Commands assume Ubuntu 22.04. Adjust package names on other distros.

### 3.1 System packages

```bash
sudo apt update
sudo apt install -y \
  bc bison build-essential ccache curl flex g++-multilib gcc-multilib \
  git git-lfs gnupg gperf imagemagick lib32ncurses5-dev lib32readline-dev \
  lib32z1-dev libelf-dev liblz4-tool libncurses5 libncurses5-dev \
  libsdl1.2-dev libssl-dev libxml2 libxml2-utils lzop pngcrush \
  rsync schedtool squashfs-tools xsltproc zip zlib1g-dev \
  python3 python-is-python3 openjdk-17-jdk repo adb fastboot
```

> LineageOS 21 (Android 14) typically needs **JDK 17**. Older branches may differ; follow the branch’s build docs if you change versions.

### 3.2 Optional: ccache (faster rebuilds)

```bash
echo 'export USE_CCACHE=1' >> ~/.bashrc
echo 'export CCACHE_EXEC=/usr/bin/ccache' >> ~/.bashrc
echo 'export CCACHE_DIR=~/.ccache' >> ~/.bashrc
source ~/.bashrc
ccache -M 50G   # size to taste
```

### 3.3 Workspace directories

```bash
mkdir -p ~/android/lineage
cd ~/android/lineage
```

This repository (`maps`) is the **project documentation and customization overlay** — not the full AOSP tree. Keep the multi-GB Lineage tree outside this git repo (or use `.gitignore` if you ever nest them).

---

## 4. Source init (LineageOS + flame)

### 4.1 Choose a branch

| Branch | Android | Notes |
|--------|---------|--------|
| `lineage-21.0` | 14 | Good default for modern device support |
| `lineage-22.0` / later | 15+ | Use if `flame` is still officially supported |

Check current Pixel 4 support: [LineageOS devices — flame](https://wiki.lineageos.org/devices/flame/).

### 4.2 Init & sync

```bash
cd ~/android/lineage

# Init LineageOS (example: 21)
repo init -u https://github.com/LineageOS/android.git -b lineage-21.0 --git-lfs

# Sync (first time: hours; use -j for parallelism)
repo sync -c -j$(nproc) --force-sync --no-clone-bundle --no-tags
```

### 4.3 Device-specific trees (flame)

Lineage’s `breakfast` / `roomservice` pulls device, kernel, and vendor trees:

```bash
cd ~/android/lineage
source build/envsetup.sh
breakfast flame
```

If `breakfast` fails, add device dependencies manually via a local manifest, e.g.  
`~/android/lineage/.repo/local_manifests/roomservice.xml` (generated or hand-written from Lineage wiki / GitHub org repos for `android_device_google_flame`, kernel, and proprietary blobs).

### 4.4 Proprietary blobs

```bash
# With a device running a compatible build, or from extract scripts:
cd device/google/flame
./extract-files.sh   # device connected via adb, or follow wiki for blob dump
```

Alternatively use TheMuppets (or Lineage’s documented vendor path) if extract-from-device is impractical — follow Lineage wiki for `flame`.

---

## 5. Minimal manifest & package set

Goal: **core framework + location services + map app only**.

You will not get a true “AOSP with three APKs” image without deep framework surgery. Practical approach:

1. Start from official Lineage for `flame`.
2. Remove product packages via device/product makefiles and overlay.
3. Disable features you do not need (telephony UI, camera HAL clients, browser, etc.).
4. Keep: `frameworks/base`, SystemUI (or replace launcher), Location, GNSS HAL, Wi‑Fi/BT as needed, media only if OsmAnd needs it for TTS/voice.

### 5.1 Local product makefile (concept)

Create or edit a device product fragment under your device tree / vendor overlay, e.g.:

```make
# vendor/mapdevice/products/mapdevice.mk  (conceptual path)

# Inherit minimal base instead of full phone product where possible
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
# Prefer inheriting Lineage device product, then stripping packages

PRODUCT_PACKAGES += \
    OsmAnd \
    # Keep location stack (already in base on most trees)
    # Do NOT add Dialer, Messaging, Browser, Camera2, Gallery, etc.

# Explicit removals (names vary by branch; verify with:
#   mgrep PRODUCT_PACKAGES | grep -i dialer
PRODUCT_PACKAGES_REMOVE += \
    Dialer \
    Messaging \
    Browser2 \
    Camera2 \
    Gallery2 \
    Contacts \
    Calendar \
    DeskClock \
    ExactCalculator \
    Music \
    QuickSearchBox \
    WallpaperPicker \
    LatinIME
```

Wire the product into the device makefile:

```make
# device/google/flame/lineage_flame.mk (or your custom product)
$(call inherit-product, vendor/mapdevice/products/mapdevice.mk)
```

Exact package names differ by Android/Lineage version — always search the tree:

```bash
cd ~/android/lineage
rg -n "PRODUCT_PACKAGES" device/google vendor/lineage | head
# Find what actually gets built for flame
```

### 5.2 Optional: local manifest for this project only

```xml
<!-- .repo/local_manifests/mapdevice.xml -->
<?xml version="1.0" encoding="UTF-8"?>
<manifest>
  <!-- Example: your kiosk overlays / prebuilt OsmAnd live in a separate git repo -->
  <project path="vendor/mapdevice"
           name="YOUR_ORG/mapdevice-vendor"
           remote="github"
           revision="main" />
</manifest>
```

This git repository can evolve into that `vendor/mapdevice` overlay once customization files are added.

---

## 6. Debloating

### 6.1 Product packages

Prefer **`PRODUCT_PACKAGES_REMOVE`** and not shipping unwanted APKs in `PRODUCT_PACKAGES` over deleting source trees (deleting trees often breaks dependencies).

### 6.2 Init / sepolicy

After removing packages, fix any `init` scripts or sepolicy that expect removed services. Build errors and boot logs (`adb logcat`) will point at leftovers.

### 6.3 Telemetry / analytics

- Do not include Google Play Services unless required.
- Disable Lineage analytics if present in Settings or via props/overlays for your branch.
- Avoid optional “stats” packages in `PRODUCT_PACKAGES`.

### 6.4 GApps decision

| Path | When |
|------|------|
| **No GApps** | OsmAnd APK as system app; fully offline-capable |
| **Minimal GApps** | Only if you insist on Google Maps / Play Services APIs |

For this project’s default (**OsmAnd offline**), **skip GApps**.

---

## 7. Preload OsmAnd as a system app

### 7.1 Obtain APK

- F-Droid / official OsmAnd site, or build from [osmandapp/OsmAnd](https://github.com/osmandapp/OsmAnd).
- Prefer a single **arm64-v8a** release matching API level of your Lineage branch.

### 7.2 Prebuilt module (example)

```text
vendor/mapdevice/apps/OsmAnd/
  Android.mk          # or Android.bp
  OsmAnd.apk
```

**Android.mk example:**

```makefile
LOCAL_PATH := $(call my-dir)
include $(CLEAR_VARS)
LOCAL_MODULE := OsmAnd
LOCAL_MODULE_CLASS := APPS
LOCAL_MODULE_TAGS := optional
LOCAL_CERTIFICATE := PRESIGNED
LOCAL_SRC_FILES := OsmAnd.apk
LOCAL_MODULE_SUFFIX := $(COMMON_ANDROID_PACKAGE_SUFFIX)
LOCAL_PRIVILEGED_MODULE := true
LOCAL_PRODUCT_MODULE := true
include $(BUILD_PREBUILT)
```

Add `OsmAnd` to `PRODUCT_PACKAGES` (see §5).

### 7.3 Privileged permissions (if needed)

For always-on location / background navigation, you may need:

```text
vendor/mapdevice/apps/OsmAnd/permissions/privapp-permissions-osmand.xml
```

```xml
<?xml version="1.0" encoding="utf-8"?>
<permissions>
  <privapp-permissions package="net.osmand.plus">
    <!-- Adjust package name to match your APK -->
    <permission name="android.permission.ACCESS_FINE_LOCATION"/>
    <permission name="android.permission.ACCESS_BACKGROUND_LOCATION"/>
    <permission name="android.permission.FOREGROUND_SERVICE"/>
    <!-- Add only what the APK declares and you intentionally grant -->
  </privapp-permissions>
</permissions>
```

Install path for priv-app is typically under `/system/priv-app` or product/priv-app depending on module flags and partition scheme (dynamic partitions on Pixel 4).

---

## 8. Kiosk mode (boot-to-map)

Desired UX: **power on → unlock (or no lock) → full-screen map only**. Disable home/recents as escape hatches where possible.

### 8.1 Default home / launcher

Set OsmAnd as the default home activity if it exposes a launcher category, **or** use a tiny dedicated kiosk launcher that only starts OsmAnd:

```xml
<!-- Example intent filter on a wrapper activity -->
<intent-filter>
  <action android:name="android.intent.action.MAIN" />
  <category android:name="android.intent.category.HOME" />
  <category android:name="android.intent.category.DEFAULT" />
</intent-filter>
```

Product property / overlay approach (framework dependent):

```bash
# System property often used for default launcher (verify for your API)
# May require overlay on frameworks/base or RoleManager defaults (Android 10+)
```

On modern Android, **roles** (`ROLE_HOME`) matter more than old `preferred activity` dumps. Options:

1. **Minimal kiosk launcher APK** as only `HOME` category app.
2. Overlay **RoleManager** / default roles config if your branch supports vendor defaults.
3. `adb shell cmd package set-home-activity …` for testing, then bake equivalent into system.

### 8.2 Disable navigation keys / gestures (kiosk)

- Overlay SystemUI to hide navigation bar, or use immersive sticky mode from the map/launcher process.
- Policy: `UserManager` restrictions / device owner (if you enroll a device-owner DPC) can lock task mode.

**Lock Task Mode (screen pinning–style, stronger):**

```bash
# Runtime test (device owner / system privileged apps can do more)
adb shell am task lock <taskId>
```

For production, implement a privileged kiosk agent that:

- Starts on `BOOT_COMPLETED`
- Starts OsmAnd
- Calls lock task / startLockTask
- Watches for crash and restarts the map activity

### 8.3 Disable status bar / keyguard (optional)

Overlays / props (branch-specific; validate on device):

```bash
# Example overlays under vendor/mapdevice/overlay/
# frameworks/base/core/res/res/values/config.xml
#   - config_enableKeyguard ...
# SystemUI: disable QS tiles you don't need
```

For a dedicated device, set **no screen lock** via Settings provider defaults or setup wizard skip.

### 8.4 Skip setup wizard

```make
PRODUCT_SYSTEM_DEFAULT_PROPERTIES += \
    ro.setupwizard.mode=DISABLED
```

(Exact property names vary; also check `persist.sys` and Lineage setup packages removal.)

---

## 9. Power, location & performance props

Add to a product makefile or `system.prop` in the device/vendor overlay:

```make
PRODUCT_SYSTEM_DEFAULT_PROPERTIES += \
    persist.sys.ui.hw=true \
    ro.config.low_ram=false \
    \
    # Prefer fixed / user-controlled brightness in the field
    # (pair with Settings defaults or a small settings app)
    \
    # Location: keep GNSS available; avoid aggressive app standby for map package
    # (use deviceidle whitelist via priv-app / power whitelist overlays)
```

### 9.1 Battery-focused practices

- Cap max CPU frequencies only if GPS still meets accuracy (test carefully).
- Prefer **airplane mode + Wi‑Fi off** when navigating fully offline; enable radios only for download/traffic.
- Fixed brightness (e.g. 30–50%) beats auto-brightness for predictable drain.
- Disable always-on display, ambient, and unnecessary sensors via overlay.
- Whitelist OsmAnd for battery optimization exemptions so navigation is not killed.

### 9.2 Location always-on when active

- Grant background location to OsmAnd (privapp + runtime defaults if forced).
- Keep Location mode **High accuracy** or **Device only** (GPS) depending on offline policy.
- Ensure GNSS HAL and `android.hardware.location.gps` feature remain in device config.

```bash
# Do not remove these features from device framework XML
# android.hardware.location
# android.hardware.location.gps
```

---

## 10. Build

```bash
cd ~/android/lineage
source build/envsetup.sh
breakfast flame

# Optional: userdebug for logcat during bring-up; user for final lean image
export TARGET_BUILD_VARIANT=userdebug

croot
brunch flame
# equivalent:
# mka bacon -j$(nproc)
```

Artifacts typically land in:

```text
$OUT/          # e.g. out/target/product/flame/
  boot.img
  vendor_boot.img   # if applicable
  dtbo.img
  super.img / system.img / product.img / vbmeta.img  # partition layout depends on build
  lineage-*-flame.zip   # recovery flashable package if using Lineage packaging
```

First build can take **several hours**. Subsequent builds with ccache are faster.

---

## 11. Flash

### 11.1 Fastboot (partition images)

```bash
adb reboot bootloader

# Match images your build produced; names vary
fastboot flash boot boot.img
fastboot flash dtbo dtbo.img
fastboot flash vendor_boot vendor_boot.img   # if present
fastboot flash vbmeta vbmeta.img --disable-verity --disable-verification  # only if you intentionally disable AVB

# Super / dynamic partitions (common on Pixel 4 era builds)
fastboot flash super super.img
# or flash individual logical images if your workflow uses fastbootd

fastboot reboot
```

### 11.2 Recovery zip (if you use Lineage recovery)

```bash
# Boot recovery, then
adb sideload lineage-21.0-*-flame.zip
```

### 11.3 Clean flash recommendation

For first kiosk image:

```bash
fastboot -w   # wipes userdata + metadata; required after major partition changes
```

---

## 12. Post-flash validation

| Check | How |
|-------|-----|
| Boots to map | Power cycle; confirm no setup wizard, map is foreground |
| GPS fix | Open OsmAnd GPS status; outdoor sky view; `adb logcat \| grep -i gnss` |
| Offline maps | Copy `.obf` / OsmAnd map files; enable offline navigation |
| Battery | Screen on, navigation running, radios off: record mA / %/hour |
| Escape hatches | Confirm home/recents do not leave kiosk (or document a recovery gesture) |
| RAM | `adb shell dumpsys meminfo` — no unexpected system apps |
| Recovery path | Verify you can still reach fastboot |

```bash
adb shell pm list packages
adb shell dumpsys location
adb shell dumpsys sensorservice | head
adb logcat -d | rg -i "osmand|gnss|location" | tail
```

---

## 13. Iteration checklist

1. **GPS** — cold start time, accuracy under tree cover, battery with GPS only.
2. **Offline maps** — preload region files on `/sdcard` or product partition.
3. **Strip more** — after stable boot, remove remaining unused packages one at a time; rebuild; retest GPS.
4. **Kiosk hardening** — crash restart loop, no status-bar pull-down, no ADB on production builds if desired.
5. **Optional online** — Wi‑Fi toggle for traffic/search without permanent GApps.

---

## 14. Project layout (this repo)

This repository holds **docs and (future) customization overlays** for the map device — not the full Lineage source tree.

```text
maps/
  README.md          # This guide
  # Planned (as the project grows):
  # vendor/mapdevice/   # product makefiles, overlays, prebuilt OsmAnd
  # scripts/           # build helpers, flash helpers
  # docs/              # GPS test notes, battery logs
  # kiosk/             # minimal launcher / lock-task agent sources
```

### Suggested next commits

- `vendor/mapdevice` product makefile stubs  
- OsmAnd prebuilt module skeleton  
- Kiosk launcher source  
- `scripts/env-check.sh` — verifies host packages / disk / repo  
- `scripts/flash-flame.sh` — consistent fastboot sequence  

### Host vs tree

| Path | Contents |
|------|----------|
| `~/android/lineage` | Full LineageOS tree (do not commit) |
| This repo | Human-facing process + overlays you own |

Add a root `.gitignore` that excludes any accidental sync of `out/`, `.repo/`, and large APKs if you later vendor them as LFS or downloads.

---

## 15. License & credits

- **LineageOS** — [lineageos.org](https://lineageos.org/) / per-project licenses in the Android tree  
- **AOSP** — Apache 2.0 (and component-specific)  
- **OsmAnd** — see OsmAnd project license (GPL-oriented for the app)  
- Device trees / kernels — respective LineageOS / Google / contributor licenses  

This documentation is provided as-is for building a personal single-purpose device. Flashing custom firmware can brick hardware, void warranty, and wipe data. Proceed at your own risk.

---

## Quick command cheat sheet

```bash
# --- Host once ---
sudo apt install -y repo adb fastboot openjdk-17-jdk ...  # see §3
mkdir -p ~/android/lineage && cd ~/android/lineage
repo init -u https://github.com/LineageOS/android.git -b lineage-21.0 --git-lfs
repo sync -c -j$(nproc)

# --- Every build ---
cd ~/android/lineage
source build/envsetup.sh
breakfast flame
brunch flame

# --- Device ---
adb reboot bootloader
fastboot flashing unlock          # once; wipes data
# flash images from $OUT — see §11
fastboot -w
fastboot reboot
```

---

## Status

| Phase | State |
|-------|--------|
| Project repo | Initialized |
| Lineage tree | Not included (sync on build host) |
| Debloat overlays | Planned |
| OsmAnd system app | Planned |
| Kiosk agent | Planned |
| First boot image | Not yet built |

When you are ready for the next step, start with **§3 Build environment setup** on a Linux machine with enough disk, then **§4 Source init**. Customization files for §5–§9 can land in this repository as `vendor/mapdevice` evolves.
