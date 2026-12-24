#!/usr/bin/env bash
# Generate GitHub release notes for Azeo Kernel.
#
# Usage:
#   scripts/azeo/release-notes.sh <version> <zip-name> <zip-sha256> [output-file]
#
# The same values can come from the environment instead:
#   VERSION=v1.10.0 ZIP_NAME=AzeoKernel-sweet-v1.10.0.zip ZIP_SHA256=... \
#     scripts/azeo/release-notes.sh
#
# Output defaults to release-notes.md in the current directory. Pass "-" as
# the output file to write to stdout.
#
# Keep the pinned component commits below in sync with scripts/azeo/build.sh.
# The build manifest attached to the release is the authoritative record.

set -euo pipefail

VERSION="${1:-${VERSION:-}}"
ZIP_NAME="${2:-${ZIP_NAME:-}}"
ZIP_SHA256="${3:-${ZIP_SHA256:-}}"
OUTPUT="${4:-${OUTPUT:-release-notes.md}}"

if [ -z "${VERSION}" ] || [ -z "${ZIP_NAME}" ] || [ -z "${ZIP_SHA256}" ]; then
  echo "Usage: $0 <version> <zip-name> <zip-sha256> [output-file]" >&2
  exit 1
fi

# Pinned components, mirrored from scripts/azeo/build.sh.
KERNELSU_SHA="5b9fd20d30f6a9e3158e0ba3b2c3c7114a76062a"
ANYKERNEL_SHA="a1777bc19c1de18741a32e34c870b72f838380dd"
GCC64_SHA="fe4e944125dc599a1b95790963e165af8d26f6d1"
GCC32_SHA="51fe0d0bfe527d8b8c92156d41ddfddd1daca069"
CLANG_VERSION="ZyCromerZ Clang 17.0.0-20230725"

KERNEL_HEAD_SHA="$(git rev-parse HEAD 2>/dev/null || echo unknown)"
BUILD_DATE="$(date -u '+%d %b %Y')"

# Previous release tag reachable from HEAD, excluding the tag being released.
PREVIOUS_TAG=""
if git rev-parse --git-dir >/dev/null 2>&1; then
  PREVIOUS_TAG="$(
    git tag --merged HEAD --list 'v*.*.*' --sort=-v:refname \
      | grep -vx "${VERSION}" \
      | head -n 1 || true
  )"
fi

# Group commit subjects since the previous tag by conventional prefix.
# Anything without a recognized prefix lands in Other changes, which is where
# most upstream kernel commits belong.
changelog_group() {
  local title="$1" pattern="$2" subjects="$3"
  local lines
  lines="$(printf '%s\n' "${subjects}" | grep -E "${pattern}" || true)"
  if [ -n "${lines}" ]; then
    local count
    count="$(printf '%s\n' "${lines}" | wc -l | tr -d ' ')"
    echo "#### ${title} (${count})"
    echo
    printf '%s\n' "${lines}" | sed 's/^/- /'
    echo
  fi
}

generate() {
  echo "Azeo Kernel ${VERSION} for Redmi Note 10 Pro / Pro Max (\`sweet\` / \`sweetin\`), built ${BUILD_DATE} from commit ${KERNEL_HEAD_SHA}."
  echo
  echo "### Compatibility"
  echo
  echo "- AOSP-based custom ROMs targeting Android 14, 15, or 16. Not for MIUI or HyperOS."
  echo "- Unlocked bootloader and custom recovery required."
  echo "- Back up your \`boot\` and \`dtbo\` partitions before flashing. That backup is your rollback path."
  echo "- Both LN8000 and BQ2597X charge pump variants are supported."
  echo "- Install a KernelSU manager that matches the KernelSU commit below if you want root."
  echo "- Testing status: CI-verified build from pinned components, with the same kernel source and configuration as the previous wrapper-era build. Device testing of this exact build is pending, so keep your backup ready."
  echo
  echo "### What's changed"
  echo
  if [ -n "${PREVIOUS_TAG}" ]; then
    local subjects
    subjects="$(git log --no-merges --format='%s' "${PREVIOUS_TAG}..HEAD" || true)"
    if [ -n "${subjects}" ]; then
      changelog_group "Features" '^(feat|feature)(\(|:)' "${subjects}"
      changelog_group "Fixes" '^fix(\(|:)' "${subjects}"
      changelog_group "Performance" '^perf(\(|:)' "${subjects}"
      changelog_group "CI and build" '^(ci|build|chore)(\(|:)' "${subjects}"
      changelog_group "Documentation" '^docs(\(|:)' "${subjects}"
      local other
      other="$(printf '%s\n' "${subjects}" | grep -vE '^(feat|feature|fix|perf|ci|build|chore|docs)(\(|:)' || true)"
      if [ -n "${other}" ]; then
        local count
        count="$(printf '%s\n' "${other}" | wc -l | tr -d ' ')"
        echo "#### Other changes (${count})"
        echo
        printf '%s\n' "${other}" | sed 's/^/- /'
        echo
      fi
      echo "Full comparison: ${PREVIOUS_TAG}...${VERSION}"
      echo
    else
      echo "Rebuild of ${PREVIOUS_TAG} with no source changes. See the build manifest for what changed in the build inputs."
      echo
    fi
  else
    echo "First standalone release from the unified source, CI, and release repository. The kernel is Linux 4.14.357-openela on the LineageOS SM6150 base with the maintained feature layer: Reflex and Vorpal governors, KProfiles, CPU and devfreq boost, thermal tuning, optional 90 Hz DTBO, SuSFS v2.4.0 hooks, and KernelSU integration."
    echo
  fi
  echo "### Components"
  echo
  echo "- Kernel source: this repository at ${KERNEL_HEAD_SHA}"
  echo "- KernelSU: MasMasBertelur/KernelSU@${KERNELSU_SHA}"
  echo "- SuSFS: v2.4.0 hooks in tree"
  echo "- AnyKernel3: MasMasBertelur/Anykernel3@${ANYKERNEL_SHA}"
  echo "- Compiler: ${CLANG_VERSION} (LLVM integrated assembler)"
  echo "- Cross compilers: greenforce-project/gcc-arm64@${GCC64_SHA}, greenforce-project/gcc-arm@${GCC32_SHA}"
  echo "- Full build inputs and verified configs are in the attached \`build-manifest.txt\`."
  echo
  echo "### Install"
  echo
  echo "1. Download \`${ZIP_NAME}\` and \`${ZIP_NAME}.sha256\`."
  echo "2. Verify the checksum: \`sha256sum -c ${ZIP_NAME}.sha256\`"
  echo "3. Back up \`boot\` and \`dtbo\` in recovery."
  echo "4. Flash the zip in recovery. Do not wipe system or data."
  echo "5. Reboot to system and install a matching KernelSU manager if you want root."
  echo
  echo "### Rollback"
  echo
  echo "Restore your backed-up \`boot\` and \`dtbo\` partitions in recovery, or reflash your ROM boot image. Your data partition is not touched by this kernel."
  echo
  echo "### Checksum"
  echo
  echo '```text'
  echo "SHA-256: ${ZIP_SHA256}"
  echo '```'
}

if [ "${OUTPUT}" = "-" ]; then
  generate
else
  generate > "${OUTPUT}"
  echo "[azeo] Release notes written to ${OUTPUT}" >&2
fi
