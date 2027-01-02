# Azeo Kernel

**A custom kernel for the Xiaomi Redmi Note 10 Pro (`sweet`) and Redmi Note
10 Pro Max (`sweetin`).**

[![Latest release](https://img.shields.io/github/v/release/AzeoLXC/android_kernel_xiaomi_sm6150?style=flat-square&label=latest)](https://github.com/AzeoLXC/android_kernel_xiaomi_sm6150/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/AzeoLXC/android_kernel_xiaomi_sm6150/total?style=flat-square)](https://github.com/AzeoLXC/android_kernel_xiaomi_sm6150/releases)
[![License: GPL-2.0](https://img.shields.io/badge/license-GPL--2.0-blue?style=flat-square)](COPYING)

[Download](https://github.com/AzeoLXC/android_kernel_xiaomi_sm6150/releases/latest)
· [Install](#install)
· [Rollback](#rollback)
· [Report a bug](https://github.com/AzeoLXC/android_kernel_xiaomi_sm6150/issues/new/choose)
· [Credits](#credits)

Azeo Kernel is tuned for smooth everyday use and gaming on AOSP-based custom
ROMs. KernelSU root and SuSFS concealment are built in, and every release is
built from pinned components with a manifest that records exactly what went
into the zip.

> [!IMPORTANT]
> Azeo Kernel is for **AOSP-based custom ROMs on Android 14, 15, or 16**.
> Android 17, including QPR2, is **experimental** and only expected to work
> on ROMs that already handle older kernels.
> It is **not for MIUI or HyperOS**. Flashing it there is unsupported and can
> leave your phone unable to boot.

## Compatibility

- **Devices:** Redmi Note 10 Pro (`sweet`) and Redmi Note 10 Pro Max
  (`sweetin`)
- **ROMs:** AOSP-based custom ROMs targeting Android 14, 15, or 16, with
  Android 17 and QPR2 as experimental targets
- **Required:** unlocked bootloader and a custom recovery such as TWRP,
  OrangeFox, or Lineage Recovery
- **Charging:** both LN8000 and BQ2597X charge pump variants are supported

Android 14 to 16 is the target range, not a promise that every ROM works
perfectly. Android 17 assumes a newer BPF subsystem than this 4.14 kernel
provides, so QPR2 builds only have a chance on ROMs that ship their own
compatibility handling for older kernels. This kernel does not spoof its
version to pretend otherwise. ROMs differ under the hood, so keep a backup
and use the rollback steps if your ROM misbehaves.

## Highlights

- **Smoother performance** from CPU governor, boost, and thermal tuning aimed
  at responsive touch, stable frame rates, and sustained gaming instead of
  early throttling. Actual clocks still depend on your ROM and temperature,
  so no fixed frequency is promised.
- **Performance profiles** through KProfiles: battery, balanced, and
  performance behavior.
- **Optional 90 Hz display mode** on supported panels. Panel variants differ
  between units, so 90 Hz is not guaranteed on every device.
- **Device fixes** for display, touchscreen, audio, and camera.
- **KernelSU root with SuSFS concealment** for apps that need root and for
  hiding it from apps that check. The manager app is installed separately.
- **Both charge pump variants** included, so charging works on LN8000 and
  BQ2597X units alike.
- Sony controller support through the standard Sony HID driver. DualSense
  support is not claimed.

## Download

Get the latest build from the
[Releases page](https://github.com/AzeoLXC/android_kernel_xiaomi_sm6150/releases/latest).

- `AzeoKernel-sweet-vX.Y.Z.zip` is the file you flash. One zip covers both
  `sweet` and `sweetin`, and the installer checks your device before flashing.
- GitHub shows the SHA-256 digest of the zip on the release page, so you can
  verify the download was not corrupted.
- `build-manifest.txt` lists exactly what the release was built from.

Older Azeo Kernel builds are kept in the
[archive repository](https://github.com/AzeoLXC/android_kernel_xiaomi_sm6150_deprecated/releases).

## Install

1. Download the zip from the release page, then verify it against the SHA-256
   digest GitHub shows for the asset.
2. **Back up your `boot` and `dtbo` partitions in recovery.** This backup is
   your way back if anything goes wrong. Do not skip it.
3. Flash the zip in recovery. Do not wipe system or data.
4. Reboot to system.
5. If you want root, install a KernelSU manager app that matches the
   KernelSU commit named in the release notes. The manager is not included
   in the zip.

Updating is the same: download the newer zip and flash it over the old one.
Your apps and data are not touched.

## Rollback

If the phone does not boot or behaves badly:

1. Reboot to recovery.
2. Restore your backed-up `boot` and `dtbo` partitions, or reflash your ROM's
   `boot` and `dtbo` images.
3. Reboot to system.

## Support

Read the release notes before flashing. Each release states its compatibility
and testing status, and the attached manifest records the exact build inputs.

Found a bug? Open an issue with the
[bug report template](https://github.com/AzeoLXC/android_kernel_xiaomi_sm6150/issues/new/choose)
and include your ROM, Android version, device variant, Azeo Kernel version,
and logs when you have them. Reports without those details usually cannot be
acted on.

Flashing a custom kernel is always at your own risk. Keep your backup until
you have used the phone normally for a while, including a full charge.

## Credits

Azeo Kernel stands on a lot of other people's work:

- [LineageOS](https://github.com/LineageOS) for the SM6150 kernel base.
- [MasMasBertelur](https://github.com/MasMasBertelur) for the feature layer on
  top of that base, including the SuSFS backport, governor ports, thermal
  tuning, and device fixes.
- [KernelSU](https://github.com/tiann/KernelSU) for the kernel root framework,
  through the [backslashxx](https://github.com/backslashxx) fork and the
  [MasMasBertelur](https://github.com/MasMasBertelur/KernelSU) fork built on
  it, which is the version integrated here.
- [SuSFS](https://gitlab.com/simonpunk/susfs4ksu) for kernel-level root
  concealment.
- [firelzrd](https://github.com/firelzrd) for the Reflex, Vorpal, and related
  scheduler and governor work.
- [ZyCromerZ](https://github.com/ZyCromerZ) for the Clang toolchain builds.
- [osm0sis](https://github.com/osm0sis) for AnyKernel3, the installer format
  used by the flashable zip.

## License

GPL-2.0, see [COPYING](COPYING). The full kernel source lives in this
repository. Developers who want to build Azeo Kernel themselves can use
[`scripts/azeo/build.sh`](scripts/azeo/build.sh), the same script CI uses.
