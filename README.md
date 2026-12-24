# Azeo Kernel for Redmi Note 10 Pro / Pro Max (`sweet` / `sweetin`)

[![Release](https://github.com/AzeoLXC/android_kernel_xiaomi_sm6150/actions/workflows/release.yml/badge.svg)](https://github.com/AzeoLXC/android_kernel_xiaomi_sm6150/actions/workflows/release.yml)
[![Latest release](https://img.shields.io/github/v/release/AzeoLXC/android_kernel_xiaomi_sm6150?style=flat-square)](https://github.com/AzeoLXC/android_kernel_xiaomi_sm6150/releases)
[![License: GPL-2.0](https://img.shields.io/badge/License-GPL--2.0-blue?style=flat-square)](COPYING)

A custom Linux kernel for the Xiaomi Redmi Note 10 Pro and Pro Max, built on the
LineageOS SM6150 tree with a maintained layer of performance, display, and root
features on top. Source, CI, and releases all live in this one repository, so
every release can be traced back to the exact commit it was built from.

- Devices: Redmi Note 10 Pro (`sweet`), Redmi Note 10 Pro Max (`sweetin`)
- SoC: Qualcomm Snapdragon 732G (SM6150 / `sdmsteppe`)
- Kernel: Linux 4.14.357-openela, localversion `-AzeoKernel`
- Base: LineageOS `lineage-24.0` plus the feature layer described below
- Package: AnyKernel3 flashable zip

## Compatibility, read this first

- **AOSP-based custom ROMs only.** This kernel targets AOSP-based Android 14, 15,
  and 16 ROMs. It is **not** made for MIUI or HyperOS, and flashing it there is
  unsupported.
- Android 14 to 16 is the target range, not a guarantee for every ROM. Custom
  ROMs differ in vendor blobs and device trees, so a specific ROM can still
  misbehave even if another one runs fine.
- You need an unlocked bootloader and a custom recovery (TWRP, OrangeFox, or
  Lineage Recovery).
- **Back up your current `boot` and `dtbo` partitions before flashing.** That
  backup is your rollback path if the phone does not boot.
- Both charge pump variants found in `sweet` units are supported: LN8000 and
  BQ2597X drivers are both enabled.
- Flashing a custom kernel is at your own risk. If something breaks, the bug
  report template asks for the details needed to actually look into it.

## Features

Everything below comes from the feature layer maintained on top of the LineageOS
base. Features are listed as they are implemented, with limits stated plainly.

### Root and concealment

- KernelSU (MasMasBertelur fork) integrated at build time using the syscall
  table tampering method (`CONFIG_KSU_TAMPER_SYSCALL_TABLE`), which avoids
  kprobe overhead on this 4.14 tree.
- SuSFS v2.4.0 hooks in the kernel for path, mount, and kstat concealment,
  symbol hiding, uname and cmdline spoofing, and open redirection.
- You still need a KernelSU manager app installed separately. Manager
  compatibility depends on the KernelSU version pinned in each release, which is
  listed in the release notes. Check that your manager matches before flashing.

### Performance

- Reflex and Vorpal CPU frequency governors, backported and tuned for this SoC,
  with Vorpal as the default choice in the defconfig.
- KProfiles for switching performance profiles, wired into CPU and devfreq
  boost behavior.
- CPU input boost and devfreq boost for touch and frame commit responsiveness.
- Thermal tuning aimed at sustained performance instead of early throttling
  stalls. Sustained clocks still depend on your ROM thermal configuration and
  ambient temperature, so no fixed frequency is promised.

### Display and device fixes

- Optional 90 Hz DTBO for supported panels. Panel variants differ between
  units, so 90 Hz is not guaranteed on every device.
- Display, touchscreen, audio, and camera fixes carried in the feature layer
  for `sweet` hardware.
- `CONFIG_HID_SONY` is enabled for Sony controllers. DualSense support is not
  claimed for this kernel.

## Download

Grab the latest build from
[Releases](https://github.com/AzeoLXC/android_kernel_xiaomi_sm6150/releases).
Each release contains:

- `AzeoKernel-sweet-vX.Y.Z.zip`, the flashable kernel. One zip covers both
  `sweet` and `sweetin`, the installer checks the device name before flashing.
- `AzeoKernel-sweet-vX.Y.Z.zip.sha256`, the checksum file.
- `build-manifest.txt`, the exact component commits and configuration the
  release was built from.

Older wrapper-era builds (`v1.9.0-2026.12.18` and earlier) stay available in the
[legacy repository](https://github.com/AzeoLXC/android_kernel_xiaomi_sm6150_deprecated/releases). New releases use plain semantic
versioning: the minor version moves on an upstream sync, the patch version moves
on a rebuild or fix against the same upstream.

## Install

1. Download the zip and its `.sha256` file from the release page.
2. Verify the checksum before flashing:

   ```bash
   sha256sum -c AzeoKernel-sweet-vX.Y.Z.zip.sha256
   ```

3. Back up `boot` and `dtbo` in your recovery if you have not already.
4. Reboot to recovery and flash the zip. Do not wipe system or data.
5. Reboot to system.
6. Install a KernelSU manager that matches the KernelSU version in the release
   notes, if you want root.

## Rollback

If the phone does not boot or behaves badly:

1. Reboot to recovery.
2. Restore your backed-up `boot` and `dtbo` partitions, or reflash your ROM
   boot image.
3. Reboot to system. Your data partition is not touched by this kernel.

## Build from source

The same script runs locally and in CI:

```bash
scripts/azeo/build.sh v1.10.0
```

It fetches the pinned toolchain and components into `.azeo-deps/`, applies the
KernelSU integration, builds `Image.gz`, `dtbo.img`, and `dtb.img`, packages the
AnyKernel3 zip, and writes the checksum and build manifest next to it. Build
dependencies are pinned to exact commits in the script, and the manifest records
what was actually used. A Linux host with the usual kernel build tools is
required; CI uses Ubuntu 24.04 because the pinned Clang 17 needs its libxml2
ABI.

## Credits

- [LineageOS](https://github.com/LineageOS) for the SM6150 kernel base.
- [MasMasBertelur](https://github.com/MasMasBertelur) (manipvlator) for the
  feature layer this kernel is built on, including the SuSFS backport, governor
  ports, and device fixes.
- [KernelSU](https://github.com/tiann/KernelSU) for the kernel root framework.
- [SuSFS](https://gitlab.com/simonpunk/susfs4ksu) for kernel-level concealment.
- [firelzrd](https://github.com/firelzrd) for the Reflex, Vorpal, and related
  scheduler work.
- [ZyCromerZ](https://github.com/ZyCromerZ) for the Clang toolchain builds.
- [osm0sis](https://github.com/osm0sis) for AnyKernel3.

## License

GPL-2.0, see [COPYING](COPYING). The kernel source in this repository is the
corresponding source for the released binaries, together with the pinned
component commits recorded in each release manifest.
