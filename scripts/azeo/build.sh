#!/usr/bin/env bash
set -euo pipefail

KERNELSU_REPO="https://github.com/MasMasBertelur/KernelSU.git"
KERNELSU_SHA="90a962a7cda600fe99b65269eaa5bdd2b0d1dd2a"

ANYKERNEL_REPO="https://github.com/MasMasBertelur/Anykernel3.git"
ANYKERNEL_SHA="a1777bc19c1de18741a32e34c870b72f838380dd"

GCC64_REPO="https://github.com/greenforce-project/gcc-arm64.git"
GCC64_SHA="fe4e944125dc599a1b95790963e165af8d26f6d1"

GCC32_REPO="https://github.com/greenforce-project/gcc-arm.git"
GCC32_SHA="51fe0d0bfe527d8b8c92156d41ddfddd1daca069"

CLANG_VERSION="17.0.0-20230725"
CLANG_TARBALL_URL="https://github.com/ZyCromerZ/Clang/releases/download/17.0.0-20230725-release/Clang-17.0.0-20230725.tar.gz"
CLANG_TARBALL_SHA256_DEFAULT="5ee4f40c6919e3e3fe0dfe8679876eb93c9748edf0b3c6e07cb3488f93efeada"

DEFCONFIG="vendor/sweet_defconfig"
LOCALVERSION="-AzeoKernel"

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

PLATFORM_CONFIGS=(
  CONFIG_BPF
  CONFIG_BPF_SYSCALL
  CONFIG_BPF_JIT
  CONFIG_CGROUP_BPF
  CONFIG_CGROUPS
  CONFIG_MEMCG
  CONFIG_MEMCG_SWAP
  CONFIG_PSI
  CONFIG_ANDROID_BINDER_IPC
  CONFIG_ANDROID_BINDERFS
  CONFIG_ASHMEM
  CONFIG_FUSE_FS
  CONFIG_EROFS_FS
  CONFIG_INCREMENTAL_FS
  CONFIG_DM_VERITY
  CONFIG_FS_ENCRYPTION
  CONFIG_FS_VERITY
  CONFIG_SECURITY_SELINUX
  CONFIG_IKCONFIG_PROC
)

OPTIONAL_CONFIGS=(
  CONFIG_KSU_SUSFS_TRY_UMOUNT
)

log() { printf '[azeo] %s\n' "$*"; }
die() { printf '[azeo] ERROR: %s\n' "$*" >&2; exit 1; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
cd "${ROOT}"

[ "$(uname -s)" = "Linux" ] \
  || die "This build script requires Linux with GNU userland, got $(uname -s). Run it on Linux or in CI."
for tool in awk curl git grep make mktemp nproc python3 readlink sed sha256sum stat tar uname; do
  command -v "${tool}" >/dev/null 2>&1 \
    || die "Required tool not found in PATH: ${tool}"
done
python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 9) else 1)' \
  || die "Python 3.9 or newer is required, got $(python3 --version 2>&1)"

VERSION="${1:-${VERSION:-dev}}"
case "${VERSION}" in
  "" | .* | -* | *[!A-Za-z0-9._-]*)
    die "Invalid version label: ${VERSION}"
    ;;
esac
[ "${#VERSION}" -le 64 ] || die "Version label too long: ${VERSION}"
OUTPUT_DIR="${2:-${OUTPUT_DIR:-${ROOT}/dist}}"
DEPS_DIR="${AZEO_DEPS_DIR:-${ROOT}/.azeo-deps}"
JOBS="${JOBS:-$(nproc)}"
case "${JOBS}" in
  "" | *[!0-9]* | 0*)
    die "JOBS must be a positive integer, got: ${JOBS}"
    ;;
esac
ZIP_NAME="AzeoKernel-sweet-${VERSION}.zip"

if [ -z "${SOURCE_DATE_EPOCH:-}" ]; then
  SOURCE_DATE_EPOCH="$(git log -1 --format=%ct HEAD 2>/dev/null || date +%s)"
fi
case "${SOURCE_DATE_EPOCH}" in
  "" | *[!0-9]*)
    die "SOURCE_DATE_EPOCH must be a non-negative integer, got: ${SOURCE_DATE_EPOCH}"
    ;;
esac
if [ "${#SOURCE_DATE_EPOCH}" -gt 10 ] || [ "${SOURCE_DATE_EPOCH}" -gt 4102444800 ]; then
  die "SOURCE_DATE_EPOCH is out of the supported range (up to 2100-01-01), got: ${SOURCE_DATE_EPOCH}"
fi

mkdir -p "${DEPS_DIR}" "${OUTPUT_DIR}"
DEPS_DIR="$(cd "${DEPS_DIR}" && pwd)"
OUTPUT_DIR="$(cd "${OUTPUT_DIR}" && pwd)"
rm -f "${OUTPUT_DIR}/${ZIP_NAME}" "${OUTPUT_DIR}/${ZIP_NAME}.sha256" \
  "${OUTPUT_DIR}/build-manifest.txt"

export SOURCE_DATE_EPOCH
export KBUILD_BUILD_USER="azeo"
export KBUILD_BUILD_HOST="buildhost"
export KBUILD_BUILD_TIMESTAMP="$(date -u -d "@${SOURCE_DATE_EPOCH}" '+%Y-%m-%d %H:%M:%S UTC' 2>/dev/null || date -u '+%Y-%m-%d %H:%M:%S UTC')"
export ZERO_AR_DATE=1
export TZ=UTC

KERNEL_HEAD_SHA="$(git rev-parse HEAD 2>/dev/null || echo unknown)"

fetch_pinned() {
  local name="$1" repo="$2" sha="$3"
  local dir="${DEPS_DIR}/${name}"

  if [ -d "${dir}/.git" ] && [ "$(git -C "${dir}" rev-parse HEAD 2>/dev/null || true)" = "${sha}" ] \
    && git -C "${dir}" reset --hard --quiet HEAD 2>/dev/null \
    && git -C "${dir}" clean -fdx --quiet 2>/dev/null; then
    log "${name} already at ${sha}, tree reset to pristine"
    return 0
  fi

  log "Fetching ${name} at ${sha}"
  rm -rf "${dir}"
  mkdir -p "${dir}"
  git -C "${dir}" init --quiet
  git -C "${dir}" remote add origin "${repo}"
  local attempt
  for attempt in 1 2 3; do
    if git -C "${dir}" fetch --quiet --depth 1 origin "${sha}"; then
      break
    fi
    if [ "${attempt}" = "3" ]; then
      die "Failed to fetch ${name} commit ${sha} from ${repo} after 3 attempts"
    fi
    log "Fetch of ${name} failed (attempt ${attempt}/3), retrying"
    sleep $((attempt * 5))
  done
  git -C "${dir}" checkout --quiet FETCH_HEAD

  local actual
  actual="$(git -C "${dir}" rev-parse HEAD)"
  [ "${actual}" = "${sha}" ] || die "${name} checkout mismatch: expected ${sha}, got ${actual}"
}

fetch_clang() {
  local dir="${DEPS_DIR}/clang"
  local tarball="${DEPS_DIR}/Clang-${CLANG_VERSION}.tar.gz"
  local hash_file="${DEPS_DIR}/clang.tarball.sha256"
  local expected="${CLANG_TARBALL_SHA256:-${CLANG_TARBALL_SHA256_DEFAULT}}"

  local clang_version=""
  if [ -x "${dir}/bin/clang" ]; then
    clang_version="$("${dir}/bin/clang" --version 2>/dev/null || true)"
  fi
  if [ -x "${dir}/bin/clang" ] && [ -x "${dir}/bin/ld.lld" ] \
    && [ -f "${dir}/.azeo-verified" ] \
    && [ "$(cat "${dir}/.azeo-verified")" = "${expected}" ] \
    && [ -f "${hash_file}" ] \
    && [ "$(cat "${hash_file}")" = "${expected}" ] \
    && case "${clang_version}" in
         *"${CLANG_VERSION%%-*}"*) true ;;
         *) false ;;
       esac; then
    log "Clang already present in ${dir} with verified tarball SHA-256"
  else
    log "Downloading ZyCromerZ Clang ${CLANG_VERSION}"
    rm -rf "${dir}"
    curl -fL --retry 3 --connect-timeout 30 --max-time 1800 \
      -o "${tarball}" "${CLANG_TARBALL_URL}" \
      || die "Failed to download Clang tarball from ${CLANG_TARBALL_URL}"
    local observed
    observed="$(sha256sum "${tarball}" | awk '{print $1}')"
    if [ "${observed}" != "${expected}" ]; then
      rm -f "${tarball}"
      die "Clang tarball SHA-256 mismatch: expected ${expected}, got ${observed}. Refusing to extract an unverified toolchain."
    fi
    mkdir -p "${dir}"
    tar -xzf "${tarball}" -C "${dir}"
    rm -f "${tarball}"
    [ -x "${dir}/bin/clang" ] \
      || die "Clang binary not found at ${dir}/bin/clang after extraction"
    [ -x "${dir}/bin/ld.lld" ] \
      || die "Clang linker not found at ${dir}/bin/ld.lld after extraction"
    printf '%s\n' "${observed}" > "${hash_file}"
    printf '%s\n' "${observed}" > "${dir}/.azeo-verified"
    log "Clang tarball SHA-256 verified before extraction"
  fi

  CLANG_TARBALL_SHA256="${expected}"
  CLANG_TARBALL_SHA256_OBSERVED="$(cat "${hash_file}")"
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

integrate_kernelsu() {
  [ -f "${KERNELSU_PATH}/kernel/Kconfig" ] \
    || die "KernelSU Kconfig not found at ${KERNELSU_PATH}/kernel/Kconfig. The pinned KernelSU layout may have changed; check commit ${KERNELSU_SHA}."

  if [ -L drivers/kernelsu ]; then
    [ "$(readlink drivers/kernelsu)" = "${KERNELSU_PATH}/kernel" ] \
      || die "drivers/kernelsu points to $(readlink drivers/kernelsu), not the pinned KernelSU at ${KERNELSU_PATH}/kernel. Remove it and rerun."
    log "drivers/kernelsu already linked to pinned KernelSU"
  elif [ -e drivers/kernelsu ]; then
    die "drivers/kernelsu exists and is not a symlink to the pinned KernelSU. Remove it and rerun."
  else
    ln -s "${KERNELSU_PATH}/kernel" drivers/kernelsu
    log "Linked drivers/kernelsu to pinned KernelSU"
  fi

  if ! grep -qxF 'obj-$(CONFIG_KSU) += kernelsu/' drivers/Makefile; then
    printf '\nobj-$(CONFIG_KSU) += kernelsu/\n' >> drivers/Makefile
    log "Registered kernelsu in drivers/Makefile"
  fi

  if ! grep -q 'drivers/kernelsu/Kconfig' drivers/Kconfig; then
    local endmenu_line tmp_file
    endmenu_line="$(awk '/^endmenu$/{line = NR} END{print line}' drivers/Kconfig)"
    [ -n "${endmenu_line}" ] \
      || die "No endmenu found in drivers/Kconfig. Refusing to guess where to register kernelsu."
    tmp_file="$(mktemp)"
    awk -v line="${endmenu_line}" \
      'NR == line {print "source \"drivers/kernelsu/Kconfig\""} {print}' \
      drivers/Kconfig > "${tmp_file}"
    cat "${tmp_file}" > drivers/Kconfig
    rm -f "${tmp_file}"
    grep -q 'drivers/kernelsu/Kconfig' drivers/Kconfig \
      || die "Failed to register kernelsu in drivers/Kconfig"
    log "Registered kernelsu in drivers/Kconfig"
  fi
}

integrate_kernelsu
if [ -n "$(git status --porcelain -- drivers/Makefile drivers/Kconfig 2>/dev/null)" ]; then
  log "Note: KernelSU integration modified tracked drivers/Makefile and/or drivers/Kconfig in this checkout. Do not commit those lines; a fresh clone has no drivers/kernelsu until this script runs."
fi

log "Applying SuSFS compatibility guards"
python3 "${SCRIPT_DIR}/guard_susfs.py" "${ROOT}"

export ARCH=arm64
export PATH="${CLANG_PATH}/bin:${GCC64_PATH}/bin:${GCC32_PATH}/bin:${PATH}"

log "Configuring with ${DEFCONFIG}"
make O=out ARCH=arm64 "${DEFCONFIG}"

config_args=(
  --file out/.config
  --set-str CONFIG_LOCALVERSION "${LOCALVERSION}"
  -d CONFIG_LOCALVERSION_AUTO
)
for cfg in "${REQUIRED_CONFIGS[@]}" "${PLATFORM_CONFIGS[@]}" "${OPTIONAL_CONFIGS[@]}"; do
  config_args+=( -e "${cfg}" )
done
scripts/config "${config_args[@]}"

make O=out ARCH=arm64 olddefconfig

log "Verifying required configs in out/.config"
missing=()
for cfg in "${REQUIRED_CONFIGS[@]}" "${PLATFORM_CONFIGS[@]}"; do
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

log "Building kernel with ${JOBS} jobs"
rm -f out/arch/arm64/boot/Image.gz out/arch/arm64/boot/dtbo.img \
  out/arch/arm64/boot/dtb.img
BUILD_START="${SECONDS}"
make -j"${JOBS}" O=out ARCH=arm64 \
  LLVM=1 \
  LLVM_IAS=1 \
  CC=clang \
  LD="${CLANG_PATH}/bin/ld.lld" \
  CLANG_TRIPLE=aarch64-linux-gnu- \
  CROSS_COMPILE="${GCC64_PATH}/bin/aarch64-elf-" \
  CROSS_COMPILE_ARM32="${GCC32_PATH}/bin/arm-eabi-"
log "Kernel build took $((SECONDS - BUILD_START))s"

for artifact in Image.gz dtbo.img dtb.img; do
  [ -s "out/arch/arm64/boot/${artifact}" ] \
    || die "Required build artifact missing or empty: out/arch/arm64/boot/${artifact}"
done
log "All required artifacts present: Image.gz, dtbo.img, dtb.img"

STAGING="$(mktemp -d)"
trap 'rm -rf "${STAGING}"' EXIT

cp -a "${ANYKERNEL_PATH}/." "${STAGING}/"
rm -rf "${STAGING}/.git"

for installer_file in anykernel.sh \
  META-INF/com/google/android/update-binary \
  META-INF/com/google/android/updater-script \
  tools/ak3-core.sh tools/busybox tools/magiskboot; do
  [ -f "${STAGING}/${installer_file}" ] \
    || die "AnyKernel3 installer file missing: ${installer_file}. The pinned AnyKernel3 layout may have changed."
done

cat > "${STAGING}/banner" <<'EOF'
Azeo Kernel
Redmi Note 10 Pro / Pro Max (sweet / sweetin)
Built by Azeo
EOF

sed -i 's/^kernel\.string=.*/kernel.string=Azeo Kernel for Redmi Note 10 Pro \/ Pro Max/' "${STAGING}/anykernel.sh"
sed -i 's/^do\.devicecheck=.*/do.devicecheck=1/' "${STAGING}/anykernel.sh"
sed -i 's/^device\.name1=.*/device.name1=sweet/' "${STAGING}/anykernel.sh"
sed -i 's/^device\.name2=.*/device.name2=sweetin/' "${STAGING}/anykernel.sh"
sed -i 's/^\(device\.name\([3-9]\|[0-9]\{2,\}\)\)=.*/\1=/' "${STAGING}/anykernel.sh"

grep -qx 'kernel.string=Azeo Kernel for Redmi Note 10 Pro / Pro Max' "${STAGING}/anykernel.sh" \
  || die "AnyKernel3 kernel.string was not set. The pinned AnyKernel3 layout may have changed."
grep -qx 'do.devicecheck=1' "${STAGING}/anykernel.sh" \
  || die "AnyKernel3 do.devicecheck was not set to 1. The pinned AnyKernel3 layout may have changed."
grep -qx 'device.name1=sweet' "${STAGING}/anykernel.sh" \
  || die "AnyKernel3 device.name1 was not set to sweet. The pinned AnyKernel3 layout may have changed."
grep -qx 'device.name2=sweetin' "${STAGING}/anykernel.sh" \
  || die "AnyKernel3 device.name2 was not set to sweetin. The pinned AnyKernel3 layout may have changed."
if grep -qE '^device\.name([3-9]|[0-9]{2,})=.+' "${STAGING}/anykernel.sh"; then
  die "AnyKernel3 still lists extra devices beyond sweet/sweetin. The pinned AnyKernel3 layout may have changed."
fi

cp out/arch/arm64/boot/Image.gz "${STAGING}/Image.gz"
cp out/arch/arm64/boot/dtbo.img "${STAGING}/dtbo.img"
cp out/arch/arm64/boot/dtb.img "${STAGING}/dtb.img"

ZIP_PATH="${OUTPUT_DIR}/${ZIP_NAME}"
rm -f "${ZIP_PATH}"

log "Packaging ${ZIP_NAME}"
python3 - "${STAGING}" "${ZIP_PATH}" "${SOURCE_DATE_EPOCH}" <<'PY'
import os
import sys
import time
import zipfile

staging, zip_path, epoch = sys.argv[1], sys.argv[2], int(sys.argv[3])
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
        if rel in ("Image.gz", "dtbo.img", "dtb.img"):
            info.compress_type = zipfile.ZIP_STORED
        else:
            info.compress_type = zipfile.ZIP_DEFLATED
        with open(full, "rb") as fh:
            zf.writestr(info, fh.read())

print(f"[azeo] Zip contains {len(entries)} files")
PY

ZIP_SHA256="$(sha256sum "${ZIP_PATH}" | awk '{print $1}')"
log "SHA-256: ${ZIP_SHA256}"

MANIFEST_PATH="${OUTPUT_DIR}/build-manifest.txt"
CLANG_VERSION_STRING="$("${CLANG_PATH}/bin/clang" --version | head -n 1)"

{
  echo "Azeo Kernel build manifest"
  echo "=========================="
  echo "Version: ${VERSION}"
  echo "Device: Redmi Note 10 Pro / Pro Max (sweet / sweetin)"
  echo "ROM target: AOSP-based Android 14, 15, or 16; Android 17 including QPR2 is experimental and depends on ROM-side BPF compatibility (not MIUI or HyperOS)"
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
  for cfg in "${REQUIRED_CONFIGS[@]}" "${PLATFORM_CONFIGS[@]}" "${OPTIONAL_CONFIGS[@]}"; do
    if grep -qx "${cfg}=y" out/.config; then
      echo "${cfg}=y"
    else
      echo "${cfg} not enabled"
    fi
  done
  if grep -qx 'CONFIG_KSU_HACK_ARM64_BRANCH_LINK=y' out/.config; then
    echo "CONFIG_KSU_HACK_ARM64_BRANCH_LINK=y (info only, not forced by this script; conflicts with CONFIG_KSU_TAMPER_SYSCALL_TABLE)"
  else
    echo "CONFIG_KSU_HACK_ARM64_BRANCH_LINK not enabled (info only, not forced by this script)"
  fi
  grep -E '^CONFIG_LOCALVERSION=' out/.config || true
} > "${MANIFEST_PATH}"

log "Done. Output in ${OUTPUT_DIR}:"
log "  ${ZIP_NAME}"
log "  build-manifest.txt"
