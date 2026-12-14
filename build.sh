#!/usr/bin/env bash
# ==============================================================================
# One-Click ArrowOS-HK 13.1 Builder for Xiaomi Redmi 10C (fog / rain / wind)
# Source: https://github.com/ArrowOS-HK (branch: arrow-13.1_ext)
# Default Variant: Vanilla (ARROW_GAPPS=false), Prebuilt Kernel 4.19
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ---- Build Configuration (override via environment variables) ----------------
ROM_DIR="${ROM_DIR:-$HOME/arrow-13.1_ext}"
ARROW_BRANCH="${ARROW_BRANCH:-arrow-13.1_ext}"
BUILD_VARIANT="${BUILD_VARIANT:-user}"            # user | userdebug | eng
BUILD_TARGET="${BUILD_TARGET:-bacon}"             # bacon | otapackage
ARROW_GAPPS="${ARROW_GAPPS:-false}"               # false = Vanilla, true = GApps
TARGET_USE_DOLBY="${TARGET_USE_DOLBY:-true}"      # true = include vendor/lunaris/dolby (SW DAP headset-safe)
TARGET_USE_MIUICAMERA="${TARGET_USE_MIUICAMERA:-true}" # true = include MIUICamera Leica 5.0 (SM6225)
DEVICE_MAINTAINER="${DEVICE_MAINTAINER:-Sidikkkkk}"
DEVICE_MAINTAINER_LINK="${DEVICE_MAINTAINER_LINK:-https://github.com/Sidikkkkk}"

USE_CCACHE="${USE_CCACHE:-1}"
CCACHE_DIR="${CCACHE_DIR:-$HOME/.ccache-arrow}"
CCACHE_SIZE="${CCACHE_SIZE:-30G}"

SYNC_JOBS="${SYNC_JOBS:-}"                        # empty = auto (recommended on ServerHive)
BUILD_JOBS="${BUILD_JOBS:-}"                      # empty = auto (no -j flag on ServerHive)
SERVERHIVE="${SERVERHIVE:-auto}"                  # auto | 1 | 0
UPLOAD_GOFILE="${UPLOAD_GOFILE:-0}"               # 1 = upload final ROM zip to GoFile
SKIP_SYNC="${SKIP_SYNC:-0}"                       # 1 = skip repo init & sync
CLEAN_BUILD="${CLEAN_BUILD:-0}"                   # 1 = m clean before build
INSTALLCLEAN="${INSTALLCLEAN:-1}"                 # 1 = m installclean before build
# ------------------------------------------------------------------------------

log()  { printf '\033[1;32m[arrow-fog]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m      %s\n' "$*"; }
err()  { printf '\033[1;31m[error]\033[0m     %s\n' "$*" >&2; }

if [[ "$(uname -m)" != "x86_64" ]]; then
    err "This script must be executed on an x86_64 Linux build host (detected: $(uname -m))."
    exit 1
fi

if [[ -x "${SCRIPT_DIR}/scripts/precheck.sh" ]]; then
    log "Running pre-flight bringup validation..."
    "${SCRIPT_DIR}/scripts/precheck.sh"
fi

for cmd in repo git rsync python3; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        err "Missing required command '$cmd'. Run ./scripts/setup_vps.sh first."
        exit 1
    fi
done

TOTAL_RAM_GB="$(awk '/MemTotal/ {printf "%.0f", $2/1024/1024}' /proc/meminfo)"
TOTAL_SWAP_GB="$(awk '/SwapTotal/ {printf "%.0f", $2/1024/1024}' /proc/meminfo)"
log "Host: $(nproc) vCPU | ${TOTAL_RAM_GB} GB RAM | ${TOTAL_SWAP_GB} GB Swap"

if (( TOTAL_RAM_GB <= 20 && TOTAL_SWAP_GB < 12 )); then
    warn "RAM is ${TOTAL_RAM_GB} GB with only ${TOTAL_SWAP_GB} GB swap. Risk of OOM!"
    warn "Recommended: run ./scripts/setup_vps.sh to enable 24GB swap before building."
fi

# Detect ServerHive / shared bare-metal environment (no -j flags, prefer mka)
IS_SERVERHIVE=0
if [[ "$SERVERHIVE" == "1" ]]; then
    IS_SERVERHIVE=1
elif [[ "$SERVERHIVE" == "auto" ]]; then
    if [[ "$(hostname -f 2>/dev/null || hostname)" == *serverhive* ]] || [[ -n "${BYOBU_BACKEND:-}" ]]; then
        IS_SERVERHIVE=1
    fi
fi

# Tune JVM heap so 16GB RAM VPS does not OOM during Metalava / R8 / Soong
if [[ -z "${_JAVA_OPTIONS:-}" ]]; then
    if (( TOTAL_RAM_GB <= 20 )); then
        export _JAVA_OPTIONS="-Xmx6g"
    else
        export _JAVA_OPTIONS="-Xmx10g"
    fi
fi

log "Configuration:"
log "  ROM_DIR          = ${ROM_DIR}"
log "  ARROW_BRANCH     = ${ARROW_BRANCH}"
log "  LUNCH TARGET     = arrow_fog-${BUILD_VARIANT}"
log "  ARROW_GAPPS      = ${ARROW_GAPPS}"
log "  TARGET_USE_DOLBY = ${TARGET_USE_DOLBY}"
log "  MIUICAMERA       = ${TARGET_USE_MIUICAMERA}"
log "  SERVERHIVE_MODE  = ${IS_SERVERHIVE} (SYNC_JOBS=${SYNC_JOBS:-auto}, BUILD_JOBS=${BUILD_JOBS:-auto})"
log "  _JAVA_OPTIONS    = ${_JAVA_OPTIONS}"

# Ensure git identity & git-lfs are configured (prevents repo init prompts & LFS pointer corruption)
if ! git config --global user.name >/dev/null 2>&1; then
    git config --global user.name "${DEVICE_MAINTAINER}"
    log "Configured git user.name=${DEVICE_MAINTAINER}"
fi
if ! git config --global user.email >/dev/null 2>&1; then
    git config --global user.email "${DEVICE_MAINTAINER}@users.noreply.github.com"
    log "Configured git user.email=${DEVICE_MAINTAINER}@users.noreply.github.com"
fi
if command -v git-lfs >/dev/null 2>&1; then
    git lfs install --skip-repo >/dev/null 2>&1 || true
fi

mkdir -p "$ROM_DIR"
cd "$ROM_DIR"

# Step 1: Repo init & local manifest
if [[ "$SKIP_SYNC" != "1" ]]; then
    if [[ ! -d ".repo" ]]; then
        log "Initializing ArrowOS-HK manifest (branch: ${ARROW_BRANCH})..."
        repo init --depth=1 \
            -u https://github.com/ArrowOS-HK/android_manifest.git \
            -b "$ARROW_BRANCH" \
            --git-lfs
    else
        log "Existing .repo detected; refreshing manifest branch ${ARROW_BRANCH}..."
        repo init --depth=1 \
            -u https://github.com/ArrowOS-HK/android_manifest.git \
            -b "$ARROW_BRANCH" \
            --git-lfs
    fi

    log "Installing local_manifests/fog.xml..."
    mkdir -p .repo/local_manifests
    cp -f "${SCRIPT_DIR}/local_manifests/fog.xml" .repo/local_manifests/fog.xml

    if [[ "$IS_SERVERHIVE" == "1" || -z "$SYNC_JOBS" ]]; then
        log "Syncing ArrowOS-HK + fog trees (auto thread scaling, no -j flag)..."
        if ! repo sync -c --no-clone-bundle --no-tags --optimized-fetch --prune --force-sync; then
            warn "Initial repo sync hit a transient error; retrying..."
            repo sync -c --no-clone-bundle --no-tags --optimized-fetch --prune --force-sync
        fi
    else
        log "Syncing ArrowOS-HK + fog trees (jobs=${SYNC_JOBS})..."
        if ! repo sync -c --no-clone-bundle --no-tags --optimized-fetch --prune --force-sync -j"$SYNC_JOBS"; then
            warn "Initial repo sync hit a transient error; retrying with -j4..."
            repo sync -c --no-clone-bundle --no-tags --optimized-fetch --prune --force-sync -j4
        fi
    fi
else
    log "SKIP_SYNC=1 set; skipping repo init/sync."
fi

# Step 2: Sync our adapted ArrowOS-HK device tree into ROM_DIR
log "Installing adapted ArrowOS-HK device tree -> device/xiaomi/fog..."
mkdir -p "${ROM_DIR}/device/xiaomi/fog"
rsync -a --delete "${SCRIPT_DIR}/device/xiaomi/fog/" "${ROM_DIR}/device/xiaomi/fog/"

# Step 2b: Prepare MIUICamera Leica 5.0 (auto-clone even under SKIP_SYNC=1, join split APK, fix trailing newline)
if [[ "$TARGET_USE_MIUICAMERA" == "true" ]]; then
    MIUI_CAM_DIR="${ROM_DIR}/vendor/xiaomi/camera"
    if [[ ! -d "$MIUI_CAM_DIR" ]]; then
        log "Cloning MIUICamera Leica 5.0 (uvite-sm6225) -> vendor/xiaomi/camera..."
        git clone --depth=1 -b uvite-sm6225 \
            https://gitlab.com/Romeo13card/proprietary_vendor_xiaomi_camera.git \
            "$MIUI_CAM_DIR"
    fi
    MIUI_APK="${MIUI_CAM_DIR}/proprietary/system/priv-app/MiuiCamera/MiuiCamera.apk"
    if [[ ! -s "$MIUI_APK" ]] && ls "${MIUI_APK}.part"* >/dev/null 2>&1; then
        log "Assembling split MiuiCamera.apk from .part* chunks..."
        cat "${MIUI_APK}.part"* > "${MIUI_APK}.tmp"
        python3 -c 'import sys, zipfile; z = zipfile.ZipFile(sys.argv[1]); assert "AndroidManifest.xml" in z.namelist()' "${MIUI_APK}.tmp"
        mv -f "${MIUI_APK}.tmp" "$MIUI_APK"
        log "Assembled MiuiCamera.apk ($(du -h "$MIUI_APK" | awk "{print \$1}"))"
    fi
    MIUI_PROP="${MIUI_CAM_DIR}/configs/properties/system.prop"
    if [[ -f "$MIUI_PROP" ]] && [[ -n "$(tail -c 1 "$MIUI_PROP" 2>/dev/null || true)" ]]; then
        printf '\n' >> "$MIUI_PROP"
    fi
fi

# Step 3: Remove conflicting Pixel kernel headers & unused hardware/xiaomi/vibrator
if [[ -f "${ROM_DIR}/hardware/google/pixel/kernel_headers/Android.bp" ]]; then
    log "Removing conflicting hardware/google/pixel/kernel_headers/Android.bp..."
    rm -f "${ROM_DIR}/hardware/google/pixel/kernel_headers/Android.bp"
fi
for unused_dir in \
    hardware/xiaomi/vibrator \
    hardware/xiaomi/megvii \
    hardware/xiaomi/hidl/powershare \
    hardware/xiaomi/sensors; do
    if [[ -d "${ROM_DIR}/${unused_dir}" ]]; then
        log "Removing unused ${unused_dir} (conflicts/unused on ArrowOS-HK fog)..."
        rm -rf "${ROM_DIR}/${unused_dir}"
    fi
done

# Verify required fog trees exist before starting build
REQ_DIRS=("device/xiaomi/fog" "vendor/xiaomi/fog" "device/xiaomi/fog-kernel" "hardware/xiaomi")
if [[ "$TARGET_USE_DOLBY" == "true" ]]; then
    REQ_DIRS+=("vendor/lunaris/dolby")
fi
if [[ "$TARGET_USE_MIUICAMERA" == "true" ]]; then
    REQ_DIRS+=("vendor/xiaomi/camera")
fi
for req_dir in "${REQ_DIRS[@]}"; do
    if [[ ! -d "${ROM_DIR}/${req_dir}" ]]; then
        err "Required tree missing: ${ROM_DIR}/${req_dir}"
        exit 1
    fi
done

# Step 4: Configure ccache
if [[ "$USE_CCACHE" == "1" ]] && command -v ccache >/dev/null 2>&1; then
    export USE_CCACHE=1
    export CCACHE_COMPRESS=1
    export CCACHE_EXEC="$(command -v ccache)"
    export CCACHE_DIR
    mkdir -p "$CCACHE_DIR"
    ccache -M "$CCACHE_SIZE" >/dev/null
    log "ccache enabled: ${CCACHE_DIR} (max ${CCACHE_SIZE}, compressed)"
fi

# Step 5: Export ArrowOS-HK flags & compile
export ARROW_GAPPS
export TARGET_USE_DOLBY
export TARGET_USE_MIUICAMERA
export DEVICE_MAINTAINER
export DEVICE_MAINTAINER_LINK
export TZ="${TZ:-Asia/Jakarta}"

log "Sourcing build/envsetup.sh..."
# Disable errexit/nounset/pipefail while sourcing AOSP envsetup.sh & running lunch
set +euo pipefail
# shellcheck disable=SC1091
source build/envsetup.sh
log "Running lunch arrow_fog-${BUILD_VARIANT}..."
if ! lunch "arrow_fog-${BUILD_VARIANT}"; then
    err "lunch arrow_fog-${BUILD_VARIANT} failed!"
    exit 1
fi

BUILD_CMD="m"
if [[ "$IS_SERVERHIVE" == "1" ]] && declare -F mka >/dev/null 2>&1; then
    BUILD_CMD="mka"
fi

if [[ "$CLEAN_BUILD" == "1" && -d "${ROM_DIR}/out" ]]; then
    log "Running ${BUILD_CMD} clean..."
    "$BUILD_CMD" clean || { err "${BUILD_CMD} clean failed!"; exit 1; }
elif [[ "$INSTALLCLEAN" == "1" && -d "${ROM_DIR}/out/target/product/fog" ]]; then
    log "Running ${BUILD_CMD} installclean..."
    "$BUILD_CMD" installclean || { err "${BUILD_CMD} installclean failed!"; exit 1; }
fi

if [[ "$IS_SERVERHIVE" == "1" || -z "$BUILD_JOBS" ]]; then
    log "Starting compilation: ${BUILD_CMD} ${BUILD_TARGET} (auto thread scaling)..."
    "$BUILD_CMD" "${BUILD_TARGET}" || { err "Build failed! Check ${ROM_DIR}/out/error.log"; exit 1; }
else
    log "Starting compilation: ${BUILD_CMD} ${BUILD_TARGET} -j${BUILD_JOBS}..."
    "$BUILD_CMD" "${BUILD_TARGET}" -j"${BUILD_JOBS}" || { err "Build failed! Check ${ROM_DIR}/out/error.log"; exit 1; }
fi
set -euo pipefail

# Step 6: Summarize output artifacts
OUT_DIR="${ROM_DIR}/out/target/product/fog"
log "========================================================================"
log "BUILD SUCCEEDED! Output artifacts in ${OUT_DIR}:"
ls -lh "${OUT_DIR}"/Arrow-*.zip "${OUT_DIR}"/boot.img "${OUT_DIR}"/vendor_boot.img "${OUT_DIR}"/dtbo.img 2>/dev/null || true
if ls "${OUT_DIR}"/Arrow-*.zip >/dev/null 2>&1; then
    sha256sum "${OUT_DIR}"/Arrow-*.zip | tee "${OUT_DIR}/SHA256SUMS.txt"
    if [[ "$UPLOAD_GOFILE" == "1" ]] && command -v curl >/dev/null 2>&1; then
        ROM_ZIP="$(ls -t "${OUT_DIR}"/Arrow-*.zip | head -n1)"
        log "Uploading ${ROM_ZIP} to GoFile..."
        GF_SERVER="$(curl -fsSL https://api.gofile.io/servers | python3 -c "import sys,json; print(json.load(sys.stdin)['data']['servers'][0]['name'])")"
        GF_RESP="$(curl -fL -F "file=@${ROM_ZIP}" "https://${GF_SERVER}.gofile.io/contents/uploadfile")"
        echo "$GF_RESP" | python3 -c "import sys,json; d=json.load(sys.stdin); print('GOFILE LINK:', d.get('data',{}).get('downloadPage', d))" | tee "${OUT_DIR}/GOFILE_URL.txt"
    fi
fi
log "========================================================================"
