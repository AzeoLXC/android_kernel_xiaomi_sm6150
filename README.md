# Azeo Kernel for Redmi Note 10 Pro / Pro Max

[![Latest release](https://img.shields.io/github/v/release/AzeoLXC/android_kernel_xiaomi_sm6150?style=flat-square)](https://github.com/AzeoLXC/android_kernel_xiaomi_sm6150/releases)
[![Downloads](https://img.shields.io/github/downloads/AzeoLXC/android_kernel_xiaomi_sm6150/total?style=flat-square)](https://github.com/AzeoLXC/android_kernel_xiaomi_sm6150/releases)
[![License: GPL-2.0](https://img.shields.io/badge/License-GPL--2.0-blue?style=flat-square)](COPYING)

A custom kernel for the Xiaomi Redmi Note 10 Pro (`sweet`) and Redmi Note 10
Pro Max (`sweetin`), tuned for smooth everyday use and gaming on AOSP-based
custom ROMs, with KernelSU root and SuSFS concealment built in.

## Is this for you?

- Your phone is a Redmi Note 10 Pro or Pro Max (`sweet` / `sweetin`).
- You run an **AOSP-based custom ROM** on Android 14, 15, or 16.
- Your bootloader is unlocked and you have a custom recovery installed
  (TWRP, OrangeFox, or Lineage Recovery).

**Not for MIUI or HyperOS.** This kernel is built for AOSP-based ROMs only.
Flashing it on MIUI or HyperOS is unsupported and can leave your phone unable
to boot.

Android 14 to 16 is the target range, not a promise that every single ROM
works perfectly. ROMs differ under the hood, so if something misbehaves on
yours, the rollback steps below get you back safely.

## Download

Get the latest build from the
[Releases page](https://github.com/AzeoLXC/android_kernel_xiaomi_sm6150/releases).

- `AzeoKernel-sweet-vX.Y.Z.zip` is the file you flash. One zip covers both
  `sweet` and `sweetin`, and the installer checks your device before flashing.
- `AzeoKernel-sweet-vX.Y.Z.zip.sha256` lets you verify the download was not
  corrupted.
- `build-manifest.txt` lists exactly what the release was built from, for
  anyone who wants to check.

Older builds from before this repository existed are kept in the
[legacy repository](https://github.com/AzeoLXC/android_kernel_xiaomi_sm6150_deprecated/releases).

## Install

1. Download the zip from the release page.
2. **Back up your `boot` and `dtbo` partitions in recovery.** This backup is
   your way back if anything goes wrong, do not skip it.
3. Flash the zip in recovery. Do not wipe system or data.
4. Reboot to system.
5. If you want root, install a KernelSU manager app that matches the
   KernelSU version named in the release notes. The manager is not included
   in the zip.

Updating later is the same: download the newer zip and flash it over the old
one. Your apps and data are not touched.

## Rollback

If the phone does not boot or behaves badly:

1. Reboot to recovery.
2. Restore your backed-up `boot` and `dtbo` partitions, or reflash your ROM's
   boot image.
3. Reboot to system.

## What you get

- **Smoother performance.** CPU governors and boost tuning aimed at responsive
  touch, stable frame rates, and sustained gaming performance instead of
  early throttling. Actual clocks still depend on your ROM and temperature,
  so no fixed frequency is promised.
- **Performance profiles.** KProfiles lets you switch between battery,
  balanced, and performance behavior.
- **Optional 90 Hz display mode** on supported panels. Panel variants differ
  between units, so 90 Hz is not guaranteed on every device.
- **Device fixes** for display, touchscreen, audio, and camera carried in the
  feature layer for this phone.
- **KernelSU root with SuSFS concealment**, for apps that need root and for
  hiding it from apps that check. You install the manager app separately.
- **Both charge pump variants supported.** Some `sweet` units ship with an
  LN8000 charge pump and others with a BQ2597X. Both drivers are included, so
  charging works either way.
- Sony controller support through the standard Sony HID driver. DualSense
  support is not claimed.

## Good to know

- Flashing a custom kernel is always at your own risk. Keep your backup until
  you have used the phone normally for a while, including a full charge.
- Each release note states its testing status honestly. Read it before
  flashing, especially the compatibility section.
- Something broken? Open an issue with the bug report template and fill in
  your ROM, Android version, and device variant. Reports without those
  details usually cannot be acted on.

## Credits

This kernel stands on a lot of other people's work:

- [LineageOS](https://github.com/LineageOS) for the SM6150 kernel base this
  repository is built on.
- [MasMasBertelur](https://github.com/MasMasBertelur) (manipvlator) for the
  feature layer on top of that base, including the SuSFS backport, governor
  ports, thermal tuning, and device fixes.
- [KernelSU](https://github.com/tiann/KernelSU) for the kernel root framework,
  through the [backslashxx](https://github.com/backslashxx/KernelSU) fork and
  the [MasMasBertelur](https://github.com/MasMasBertelur/KernelSU) fork built
  on it, which is the version integrated here.
- [SuSFS](https://gitlab.com/simonpunk/susfs4ksu) for kernel-level root
  concealment.
- [firelzrd](https://github.com/firelzrd) for the Reflex, Vorpal, and related
  scheduler and governor work.
- [ZyCromerZ](https://github.com/ZyCromerZ) for the Clang toolchain builds.
- [osm0sis](https://github.com/osm0sis) for AnyKernel3, the installer format
  used by the flashable zip.

## License

GPL-2.0, see [COPYING](COPYING). The full kernel source lives in this
repository, and every release records the exact component versions it was
built from in its `build-manifest.txt`. Developers who want to build it
themselves can use [`scripts/azeo/build.sh`](scripts/azeo/build.sh), the same
script CI uses.
