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
# Optional environment:
#   RELEASE_TESTING_STATUS  One honest sentence about device testing for this
#                           exact build. Set it per release; the default does
#                           not claim device testing.
#   GITHUB_REPOSITORY       owner/repo slug for compare links. GitHub Actions
#                           provides it automatically.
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
REPOSITORY="${GITHUB_REPOSITORY:-AzeoLXC/android_kernel_xiaomi_sm6150}"
TESTING_STATUS="${RELEASE_TESTING_STATUS:-CI-verified build from pinned components. Device testing is not claimed for every ROM, so keep your backup ready.}"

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

# Print one changelog group, capped so an upstream sync with hundreds of
# commits stays readable. The full list is one compare link away.
CHANGELOG_LIMIT=25
changelog_group() {
  local title="$1" pattern="$2" subjects="$3"
  local lines count
  lines="$(printf '%s\n' "${subjects}" | grep -E "${pattern}" || true)"
  if [ -n "${lines}" ]; then
    count="$(printf '%s\n' "${lines}" | wc -l | tr -d ' ')"
    echo "#### ${title} (${count})"
    echo
    printf '%s\n' "${lines}" | head -n "${CHANGELOG_LIMIT}" | sed 's/^/- /'
    if [ "${count}" -gt "${CHANGELOG_LIMIT}" ]; then
      echo "- ...and $((count - CHANGELOG_LIMIT)) more in the full comparison below"
    fi
    echo
  fi
}

generate() {
  echo "## Azeo Kernel ${VERSION}"
  echo
  echo "For the Xiaomi Redmi Note 10 Pro (\`sweet\`) and Redmi Note 10 Pro Max (\`sweetin\`). Built ${BUILD_DATE} from commit \`${KERNEL_HEAD_SHA}\`."
  echo
  echo "> [!IMPORTANT]"
  echo "> For AOSP-based custom ROMs on Android 14, 15, or 16. **Not for MIUI or HyperOS.**"
  echo
  echo "### Compatibility"
  echo
  echo "- Unlocked bootloader and custom recovery required."
  echo "- Back up your \`boot\` and \`dtbo\` partitions before flashing. That backup is your rollback path."
  echo "- Both LN8000 and BQ2597X charge pump variants are supported."
  echo "- Install a KernelSU manager that matches the KernelSU commit below if you want root. The manager is not included in the zip."
  echo "- Testing status: ${TESTING_STATUS}"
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
        changelog_group "Kernel and upstream" '.' "${other}"
      fi
      echo "Full comparison: [${PREVIOUS_TAG}...${VERSION}](https://github.com/${REPOSITORY}/compare/${PREVIOUS_TAG}...${VERSION})"
      echo
    else
      echo "Rebuild of ${PREVIOUS_TAG} with no source changes. See the build manifest for what changed in the build inputs."
      echo
    fi
  else
    echo "Azeo Kernel on Linux 4.14.357-openela: Reflex and Vorpal governors, KProfiles, CPU and devfreq boost, thermal tuning, optional 90 Hz DTBO, SuSFS v2.4.0 hooks, and KernelSU integration."
    echo
  fi
  echo "### Install"
  echo
  echo "1. Download \`${ZIP_NAME}\` and \`${ZIP_NAME}.sha256\` below."
  echo "2. Verify the checksum: \`sha256sum -c ${ZIP_NAME}.sha256\`"
  echo "3. Back up \`boot\` and \`dtbo\` in recovery."
  echo "4. Flash the zip in recovery. Do not wipe system or data."
  echo "5. Reboot to system and install a matching KernelSU manager if you want root."
  echo
  echo "### Rollback"
  echo
  echo "Restore your backed-up \`boot\` and \`dtbo\` partitions in recovery, or reflash your ROM boot image. Your data partition is not touched by this kernel."
  echo
  echo "### Components"
  echo
  echo "- Kernel source: this repository at \`${KERNEL_HEAD_SHA}\`"
  echo "- KernelSU: [MasMasBertelur/KernelSU@${KERNELSU_SHA:0:7}](https://github.com/MasMasBertelur/KernelSU/commit/${KERNELSU_SHA})"
  echo "- SuSFS: v2.4.0 hooks in tree"
  echo "- AnyKernel3: [MasMasBertelur/Anykernel3@${ANYKERNEL_SHA:0:7}](https://github.com/MasMasBertelur/Anykernel3/commit/${ANYKERNEL_SHA})"
  echo "- Compiler: ${CLANG_VERSION} (LLVM integrated assembler)"
  echo "- Cross compilers: [greenforce-project/gcc-arm64@${GCC64_SHA:0:7}](https://github.com/greenforce-project/gcc-arm64/commit/${GCC64_SHA}), [greenforce-project/gcc-arm@${GCC32_SHA:0:7}](https://github.com/greenforce-project/gcc-arm/commit/${GCC32_SHA})"
  echo "- Full build inputs and verified configs are in the attached \`build-manifest.txt\`."
  echo
  echo "### Checksum"
  echo
  echo '```text'
  echo "${ZIP_SHA256}  ${ZIP_NAME}"
  echo '```'
  echo
  echo "Credits: LineageOS, MasMasBertelur, KernelSU and its backslashxx fork, SuSFS, firelzrd, ZyCromerZ, and osm0sis. Full credits are in the README."
}

if [ "${OUTPUT}" = "-" ]; then
  generate
else
  generate > "${OUTPUT}"
  echo "[azeo] Release notes written to ${OUTPUT}" >&2
fi
