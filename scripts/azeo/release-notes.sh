#!/usr/bin/env bash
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

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_SCRIPT="${SCRIPT_DIR}/build.sh"
pin_value() {
  local value
  value="$(grep -m 1 "^$1=" "${BUILD_SCRIPT}" | cut -d '"' -f 2 || true)"
  if [ -z "${value}" ]; then
    echo "Could not read $1 from ${BUILD_SCRIPT}" >&2
    exit 1
  fi
  printf '%s' "${value}"
}
KERNELSU_SHA="$(pin_value KERNELSU_SHA)"
ANYKERNEL_SHA="$(pin_value ANYKERNEL_SHA)"
GCC64_SHA="$(pin_value GCC64_SHA)"
GCC32_SHA="$(pin_value GCC32_SHA)"
CLANG_VERSION="ZyCromerZ Clang $(pin_value CLANG_VERSION)"

KERNEL_HEAD_SHA="$(git rev-parse HEAD 2>/dev/null || echo unknown)"
BUILD_DATE="$(date -u '+%d %b %Y')"

PREVIOUS_TAG=""
if git rev-parse --git-dir >/dev/null 2>&1; then
  PREVIOUS_TAG="$(
    {
      git tag --merged HEAD --list 'v*.*.*' | grep -v -- '-' || true
      printf '%s\n' "${VERSION}"
    } | sort -V -u \
      | awk -v version="${VERSION}" \
          '$0 == version {exit} {previous = $0} END {print previous}'
  )"
fi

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
  echo "> For AOSP-based custom ROMs on Android 14, 15, or 16. Android 17, including QPR2, is experimental and depends on ROM-side compatibility with older kernels. **Not for MIUI or HyperOS.**"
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
      changelog_group "Features" '^(feat|feature)(\([^)]*\))?!?:' "${subjects}"
      changelog_group "Fixes" '^fix(\([^)]*\))?!?:' "${subjects}"
      changelog_group "Performance" '^perf(\([^)]*\))?!?:' "${subjects}"
      changelog_group "CI and build" '^(ci|build|chore)(\([^)]*\))?!?:' "${subjects}"
      changelog_group "Documentation" '^docs(\([^)]*\))?!?:' "${subjects}"
      local other
      other="$(printf '%s\n' "${subjects}" | grep -vE '^(feat|feature|fix|perf|ci|build|chore|docs)(\([^)]*\))?!?:' || true)"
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
  echo "1. Download \`${ZIP_NAME}\` below."
  echo "2. Verify the download against the SHA-256 digest GitHub shows for the asset, also listed under Checksum below."
  echo "3. Back up \`boot\` and \`dtbo\` in recovery."
  echo "4. Flash the zip in recovery. Do not wipe system or data."
  echo "5. Reboot to system and install a matching KernelSU manager if you want root."
  echo
  echo "### Rollback"
  echo
  echo "Restore your backed-up \`boot\` and \`dtbo\` partitions in recovery, or reflash your ROM \`boot\` and \`dtbo\` images. Your data partition is not touched by this kernel."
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
