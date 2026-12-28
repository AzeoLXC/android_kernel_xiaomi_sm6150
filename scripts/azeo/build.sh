#!/usr/bin/env bash
# Azeo Kernel build script. The same script runs locally and in CI.
#
# Usage:
#   scripts/azeo/build.sh [version] [output-dir]
#
# Examples:
#   scripts/azeo/build.sh v1.10.0
#   VERSION=v1.10.0 scripts/azeo/build.sh
#
# Environment overrides:
#   AZEO_DEPS_DIR          Where pinned dependencies are fetched (default: .azeo-deps)
#   CLANG_TARBALL_SHA256   Optional override for the pinned Clang tarball
#                          SHA-256 below. A fresh download must match it.
#   JOBS                   Parallel make jobs (default: nproc)

set -euo pipefail

# ---------------------------------------------------------------------------
# Pinned dependencies. Update these deliberately, one commit per bump, and
# note the reason in the commit title. Nothing here tracks a moving branch.
# ---------------------------------------------------------------------------
KERNELSU_REPO="https://github.com/MasMasBertelur/KernelSU.git"
KERNELSU_SHA="5b9fd20d30f6a9e3158e0ba3b2c3c7114a76062a"

ANYKERNEL_REPO="https://github.com/MasMasBertelur/Anykernel3.git"
ANYKERNEL_SHA="a1777bc19c1de18741a32e34c870b72f838380dd"

GCC64_REPO="https://github.com/greenforce-project/gcc-arm64.git"
GCC64_SHA="fe4e944125dc599a1b95790963e165af8d26f6d1"

GCC32_REPO="https://github.com/greenforce-project/gcc-arm.git"
GCC32_SHA="51fe0d0bfe527d8b8c92156d41ddfddd1daca069"

CLANG_VERSION="17.0.0-20230725"
CLANG_TARBALL_URL="https://github.com/ZyCromerZ/Clang/releases/download/17.0.0-20230725-release/Clang-17.0.0-20230725.tar.gz"
# Observed from the first verified build manifest (v1.10.0-rc1 dry build).
# CLANG_TARBALL_SHA256 in the environment overrides this when set.
CLANG_TARBALL_SHA256_DEFAULT="5ee4f40c6919e3e3fe0dfe8679876eb93c9748edf0b3c6e07cb3488f93efeada"

DEFCONFIG="vendor/sweet_defconfig"
LOCALVERSION="-AzeoKernel"

# Configs that must be enabled in the final .config. The build fails and
# lists every missing one instead of silently shipping without it.
REQUIRED_CONFIGS=(
  CONFIG_KSU
  CONFIG_KSU_TAMPER_SYSCALL_TABLE
  CONFIG_KSU_SUSFS
  CONFIG_KSU_SUSFS_SUS_PATH
  CONFIG_KSU_SUSFS_SUS_MOUNT
  CONFIG_KSU_SUSFS_SUS_KSTAT
  CONFIG_KSU_SUSFS_SPOOF_UNAME
  CONFIG_KSU_SUSFS_ENABLE_LOG
  CONFIG_KSU_SUSFS_HIDE_KSU_SUSFS_SYMBOLS
  CONFIG_KSU_SUSFS_SPOOF_CMDLINE_OR_BOOTCONFIG
  CONFIG_KSU_SUSFS_OPEN_REDIRECT
  CONFIG_KSU_SUSFS_SUS_MAP
  CONFIG_CHARGER_LN8000
  CONFIG_BQ2597X_CHARGE_PUMP
)

# Configs that are enabled when the Kconfig symbol exists, but only warn when
# it does not. CONFIG_KSU_SUSFS_TRY_UMOUNT is not defined by every SuSFS tree,
# and scripts/config plus olddefconfig would otherwise drop it silently.
OPTIONAL_CONFIGS=(
  CONFIG_KSU_SUSFS_TRY_UMOUNT
)

log() { printf '[azeo] %s\n' "$*"; }
die() { printf '[azeo] ERROR: %s\n' "$*" >&2; exit 1; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
cd "${ROOT}"

VERSION="${1:-${VERSION:-dev}}"
OUTPUT_DIR="${2:-${OUTPUT_DIR:-${ROOT}/dist}}"
DEPS_DIR="${AZEO_DEPS_DIR:-${ROOT}/.azeo-deps}"
JOBS="${JOBS:-$(nproc)}"
ZIP_NAME="AzeoKernel-sweet-${VERSION}.zip"

mkdir -p "${DEPS_DIR}" "${OUTPUT_DIR}"

# Reproducible build metadata. SOURCE_DATE_EPOCH comes from the HEAD commit
# time when available so rebuilds of the same commit stay comparable.
if [ -z "${SOURCE_DATE_EPOCH:-}" ]; then
  SOURCE_DATE_EPOCH="$(git log -1 --format=%ct HEAD 2>/dev/null || date +%s)"
fi
export SOURCE_DATE_EPOCH
export KBUILD_BUILD_USER="Azeo"
export KBUILD_BUILD_HOST="AzeoLab"
export KBUILD_BUILD_TIMESTAMP="$(date -u -d "@${SOURCE_DATE_EPOCH}" '+%Y-%m-%d %H:%M:%S UTC' 2>/dev/null || date -u '+%Y-%m-%d %H:%M:%S UTC')"
export ZERO_AR_DATE=1
export TZ=UTC

KERNEL_HEAD_SHA="$(git rev-parse HEAD 2>/dev/null || echo unknown)"

# ---------------------------------------------------------------------------
# Dependency fetching, pinned to exact commits
# ---------------------------------------------------------------------------
fetch_pinned() {
  local name="$1" repo="$2" sha="$3"
  local dir="${DEPS_DIR}/${name}"

  if [ -d "${dir}/.git" ] && [ "$(git -C "${dir}" rev-parse HEAD 2>/dev/null || true)" = "${sha}" ]; then
    log "${name} already at ${sha}"
    return 0
  fi

  log "Fetching ${name} at ${sha}"
  rm -rf "${dir}"
  mkdir -p "${dir}"
  git -C "${dir}" init --quiet
  git -C "${dir}" remote add origin "${repo}"
  git -C "${dir}" fetch --quiet --depth 1 origin "${sha}" \
    || die "Failed to fetch ${name} commit ${sha} from ${repo}"
  git -C "${dir}" checkout --quiet FETCH_HEAD

  local actual
  actual="$(git -C "${dir}" rev-parse HEAD)"
  [ "${actual}" = "${sha}" ] || die "${name} checkout mismatch: expected ${sha}, got ${actual}"
}

fetch_clang() {
  local dir="${DEPS_DIR}/clang"
  local tarball="${DEPS_DIR}/Clang-${CLANG_VERSION}.tar.gz"
  local hash_file="${DEPS_DIR}/clang.tarball.sha256"

  if [ -x "${dir}/bin/clang" ]; then
    log "Clang already present in ${dir}"
  else
    log "Downloading ZyCromerZ Clang ${CLANG_VERSION}"
    curl -fL --retry 3 -o "${tarball}" "${CLANG_TARBALL_URL}" \
      || die "Failed to download Clang tarball from ${CLANG_TARBALL_URL}"
    sha256sum "${tarball}" | awk '{print $1}' > "${hash_file}"
    mkdir -p "${dir}"
    tar -xzf "${tarball}" -C "${dir}"
    rm -f "${tarball}"
  fi

  [ -x "${dir}/bin/clang" ] || die "Clang binary not found at ${dir}/bin/clang after extraction"

  if [ -f "${hash_file}" ]; then
    CLANG_TARBALL_SHA256_OBSERVED="$(cat "${hash_file}")"
  else
    CLANG_TARBALL_SHA256_OBSERVED="unknown (cached toolchain, tarball hash not recorded)"
  fi

  CLANG_TARBALL_SHA256="${CLANG_TARBALL_SHA256:-${CLANG_TARBALL_SHA256_DEFAULT}}"
  if [ -n "${CLANG_TARBALL_SHA256}" ] && [ -f "${hash_file}" ]; then
    [ "${CLANG_TARBALL_SHA256_OBSERVED}" = "${CLANG_TARBALL_SHA256}" ] \
      || die "Clang tarball SHA-256 mismatch: expected ${CLANG_TARBALL_SHA256}, got ${CLANG_TARBALL_SHA256_OBSERVED}. Refusing to build with an unverified toolchain."
    log "Clang tarball SHA-256 verified"
  else
    log "Clang tarball SHA-256: ${CLANG_TARBALL_SHA256_OBSERVED} (recorded in manifest)"
  fi
}

fetch_pinned kernelsu "${KERNELSU_REPO}" "${KERNELSU_SHA}"
fetch_pinned anykernel3 "${ANYKERNEL_REPO}" "${ANYKERNEL_SHA}"
fetch_pinned gcc64 "${GCC64_REPO}" "${GCC64_SHA}"
fetch_pinned gcc32 "${GCC32_REPO}" "${GCC32_SHA}"
fetch_clang

CLANG_PATH="${DEPS_DIR}/clang"
GCC64_PATH="${DEPS_DIR}/gcc64"
GCC32_PATH="${DEPS_DIR}/gcc32"
KERNELSU_PATH="${DEPS_DIR}/kernelsu"
ANYKERNEL_PATH="${DEPS_DIR}/anykernel3"

# ---------------------------------------------------------------------------
# KernelSU integration
#
# The pinned KernelSU tree is linked into drivers/kernelsu and registered in
# drivers/Makefile and drivers/Kconfig. This mirrors what KernelSU setup.sh
# does, without executing a script fetched from a moving branch. Every step
# is idempotent so local rebuilds do not stack duplicate lines.
# ---------------------------------------------------------------------------
integrate_kernelsu() {
  [ -f "${KERNELSU_PATH}/kernel/Kconfig" ] \
    || die "KernelSU Kconfig not found at ${KERNELSU_PATH}/kernel/Kconfig. The pinned KernelSU layout may have changed; check commit ${KERNELSU_SHA}."

  if [ -e drivers/kernelsu ] || [ -L drivers/kernelsu ]; then
    log "drivers/kernelsu already present, keeping it"
  else
    ln -s "${KERNELSU_PATH}/kernel" drivers/kernelsu
    log "Linked drivers/kernelsu to pinned KernelSU"
  fi

  if ! grep -q 'kernelsu' drivers/Makefile; then
    printf '\nobj-$(CONFIG_KSU) += kernelsu/\n' >> drivers/Makefile
    log "Registered kernelsu in drivers/Makefile"
  fi

  if ! grep -q 'drivers/kernelsu/Kconfig' drivers/Kconfig; then
    # Insert before the closing endmenu, mirroring KernelSU setup.sh, so the
    # KernelSU menu lands inside the Device Drivers menu.
    sed -i '/^endmenu/i source "drivers/kernelsu/Kconfig"' drivers/Kconfig
    grep -q 'drivers/kernelsu/Kconfig' drivers/Kconfig \
      || die "Failed to register kernelsu in drivers/Kconfig"
    log "Registered kernelsu in drivers/Kconfig"
  fi
}

integrate_kernelsu

# Guard optional SuSFS handlers in the pinned KernelSU against kernel headers
# that do not define their command IDs yet. Idempotent, fails hard with a
# clear message when the expected code shape is not found.
log "Applying SuSFS compatibility guards"
python3 "${SCRIPT_DIR}/guard_susfs.py" "${ROOT}"

# ---------------------------------------------------------------------------
# Configure
# ---------------------------------------------------------------------------
export ARCH=arm64
export PATH="${CLANG_PATH}/bin:${GCC64_PATH}/bin:${GCC32_PATH}/bin:${PATH}"

log "Configuring with ${DEFCONFIG}"
make O=out ARCH=arm64 "${DEFCONFIG}"

config_args=(
  --file out/.config
  --set-str CONFIG_LOCALVERSION "${LOCALVERSION}"
  -d CONFIG_LOCALVERSION_AUTO
)
for cfg in "${REQUIRED_CONFIGS[@]}" "${OPTIONAL_CONFIGS[@]}"; do
  config_args+=( -e "${cfg}" )
done
scripts/config "${config_args[@]}"

make O=out ARCH=arm64 olddefconfig

# Assert the final .config. scripts/config happily sets symbols that Kconfig
# does not define, and olddefconfig then drops them without a word, so the
# only trustworthy check is the resolved config itself.
log "Verifying required configs in out/.config"
missing=()
for cfg in "${REQUIRED_CONFIGS[@]}"; do
  grep -qx "${cfg}=y" out/.config || missing+=( "${cfg}" )
done
if [ "${#missing[@]}" -gt 0 ]; then
  printf '[azeo] ERROR: required configs missing from final .config:\n' >&2
  printf '  %s\n' "${missing[@]}" >&2
  die "Fix the defconfig or Kconfig dependencies for the configs above. Refusing to ship a kernel without them."
fi

for cfg in "${OPTIONAL_CONFIGS[@]}"; do
  if grep -qx "${cfg}=y" out/.config; then
    log "Optional config ${cfg} is enabled"
  else
    log "WARNING: optional config ${cfg} is not enabled. The symbol is probably not defined by this SuSFS tree. Continuing without it."
  fi
done

grep -qx "CONFIG_LOCALVERSION=\"${LOCALVERSION}\"" out/.config \
  || die "CONFIG_LOCALVERSION is not ${LOCALVERSION} in final .config"
if grep -qx 'CONFIG_LOCALVERSION_AUTO=y' out/.config; then
  die "CONFIG_LOCALVERSION_AUTO is still enabled in final .config"
fi

# ---------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------
log "Building kernel with ${JOBS} jobs"
make -j"${JOBS}" O=out ARCH=arm64 \
  LLVM=1 \
  LLVM_IAS=1 \
  CC=clang \
  LD="${CLANG_PATH}/bin/ld.lld" \
  CLANG_TRIPLE=aarch64-linux-gnu- \
  CROSS_COMPILE="${GCC64_PATH}/bin/aarch64-elf-" \
  CROSS_COMPILE_ARM32="${GCC32_PATH}/bin/arm-eabi-"

# Required artifacts. A missing dtbo or dtb is a failed build, not a zip that
# quietly ships without it.
for artifact in Image.gz dtbo.img dtb.img; do
  [ -f "out/arch/arm64/boot/${artifact}" ] \
    || die "Required build artifact missing: out/arch/arm64/boot/${artifact}"
done
log "All required artifacts present: Image.gz, dtbo.img, dtb.img"

# ---------------------------------------------------------------------------
# Package with AnyKernel3
# ---------------------------------------------------------------------------
STAGING="$(mktemp -d)"
trap 'rm -rf "${STAGING}"' EXIT

cp -a "${ANYKERNEL_PATH}/." "${STAGING}/"
rm -rf "${STAGING}/.git"

cat > "${STAGING}/banner" <<'EOF'
Azeo Kernel
Redmi Note 10 Pro / Pro Max (sweet / sweetin)
Built by Azeo
EOF

sed -i 's/^kernel\.string=.*/kernel.string=Azeo Kernel for Redmi Note 10 Pro \/ Pro Max/' "${STAGING}/anykernel.sh"
sed -i 's/^device\.name1=.*/device.name1=sweet/' "${STAGING}/anykernel.sh"
sed -i 's/^device\.name2=.*/device.name2=sweetin/' "${STAGING}/anykernel.sh"

grep -qx 'device.name1=sweet' "${STAGING}/anykernel.sh" \
  || die "AnyKernel3 device.name1 was not set to sweet. The pinned AnyKernel3 layout may have changed."
grep -qx 'device.name2=sweetin' "${STAGING}/anykernel.sh" \
  || die "AnyKernel3 device.name2 was not set to sweetin. The pinned AnyKernel3 layout may have changed."

cp out/arch/arm64/boot/Image.gz "${STAGING}/Image.gz"
cp out/arch/arm64/boot/dtbo.img "${STAGING}/dtbo.img"
cp out/arch/arm64/boot/dtb.img "${STAGING}/dtb.img"

ZIP_PATH="${OUTPUT_DIR}/${ZIP_NAME}"
rm -f "${ZIP_PATH}"

# Deterministic zip: sorted entries, fixed timestamps from SOURCE_DATE_EPOCH,
# preserved file modes, no host-specific extra fields.
log "Packaging ${ZIP_NAME}"
python3 - "${STAGING}" "${ZIP_PATH}" "${SOURCE_DATE_EPOCH}" <<'PY'
import os
import sys
import time
import zipfile

staging, zip_path, epoch = sys.argv[1], sys.argv[2], int(sys.argv[3])
# Zip timestamps cannot represent dates before 1980.
date_time = time.gmtime(max(epoch, 315532800))[:6]

entries = []
for dirpath, dirnames, filenames in os.walk(staging):
    dirnames.sort()
    for name in filenames:
        full = os.path.join(dirpath, name)
        rel = os.path.relpath(full, staging)
        if rel == "README.md" or rel.endswith("placeholder"):
            continue
        entries.append((rel, full))
entries.sort()

with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
    for rel, full in entries:
        info = zipfile.ZipInfo(rel, date_time=date_time)
        info.external_attr = (os.stat(full).st_mode & 0xFFFF) << 16
        info.compress_type = zipfile.ZIP_DEFLATED
        with open(full, "rb") as fh:
            zf.writestr(info, fh.read())

print(f"[azeo] Zip contains {len(entries)} files")
PY

ZIP_SHA256="$(sha256sum "${ZIP_PATH}" | awk '{print $1}')"
printf '%s  %s\n' "${ZIP_SHA256}" "${ZIP_NAME}" > "${ZIP_PATH}.sha256"
log "SHA-256: ${ZIP_SHA256}"

# ---------------------------------------------------------------------------
# Build manifest
# ---------------------------------------------------------------------------
MANIFEST_PATH="${OUTPUT_DIR}/build-manifest.txt"
CLANG_VERSION_STRING="$("${CLANG_PATH}/bin/clang" --version | head -n 1)"

{
  echo "Azeo Kernel build manifest"
  echo "=========================="
  echo "Version: ${VERSION}"
  echo "Device: Redmi Note 10 Pro / Pro Max (sweet / sweetin)"
  echo "ROM target: AOSP-based Android 14, 15, or 16 (not MIUI or HyperOS)"
  echo "Root: KernelSU with SuSFS (manager app installed separately)"
  echo "Zip: ${ZIP_NAME}"
  echo "Zip SHA-256: ${ZIP_SHA256}"
  echo "Kernel source commit: ${KERNEL_HEAD_SHA}"
  echo "Source date epoch: ${SOURCE_DATE_EPOCH}"
  echo "Build user/host: ${KBUILD_BUILD_USER}@${KBUILD_BUILD_HOST}"
  echo "Defconfig: ${DEFCONFIG}"
  echo "Localversion: ${LOCALVERSION}"
  echo
  echo "Components (pinned)"
  echo "-------------------"
  echo "KernelSU: MasMasBertelur/KernelSU@${KERNELSU_SHA}"
  echo "AnyKernel3: MasMasBertelur/Anykernel3@${ANYKERNEL_SHA}"
  echo "GCC arm64: greenforce-project/gcc-arm64@${GCC64_SHA}"
  echo "GCC arm: greenforce-project/gcc-arm@${GCC32_SHA}"
  echo "Clang: ZyCromerZ ${CLANG_VERSION}"
  echo "Clang version string: ${CLANG_VERSION_STRING}"
  echo "Clang tarball URL: ${CLANG_TARBALL_URL}"
  echo "Clang tarball SHA-256: ${CLANG_TARBALL_SHA256_OBSERVED}"
  echo
  echo "Artifacts"
  echo "---------"
  for artifact in Image.gz dtbo.img dtb.img; do
    size="$(stat -c %s "out/arch/arm64/boot/${artifact}")"
    echo "${artifact}: ${size} bytes"
  done
  echo
  echo "Enabled configs (verified in final .config)"
  echo "-------------------------------------------"
  for cfg in "${REQUIRED_CONFIGS[@]}" "${OPTIONAL_CONFIGS[@]}"; do
    if grep -qx "${cfg}=y" out/.config; then
      echo "${cfg}=y"
    else
      echo "${cfg} not enabled"
    fi
  done
  grep -E '^CONFIG_LOCALVERSION=' out/.config || true
} > "${MANIFEST_PATH}"

log "Done. Output in ${OUTPUT_DIR}:"
log "  ${ZIP_NAME}"
log "  ${ZIP_NAME}.sha256"
log "  build-manifest.txt"
