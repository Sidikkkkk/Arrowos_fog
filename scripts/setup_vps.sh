#!/usr/bin/env bash
# ==============================================================================
# VPS / Ubuntu Linux Environment Setup for ArrowOS-HK 13.1 (Redmi 10C / fog)
# Tuned for 16GB RAM + 4 vCPU + 250GB+ SSD/NVMe VPS (and larger machines)
# ==============================================================================
set -euo pipefail

SWAP_SIZE_GB="${SWAP_SIZE_GB:-24}"
SWAP_FILE="${SWAP_FILE:-/swapfile}"

log()  { printf '\033[1;34m[setup]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m  %s\n' "$*"; }
err()  { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; }

if [[ "$(uname -m)" != "x86_64" ]]; then
    err "AOSP/ArrowOS compilation requires an x86_64 Linux host (detected: $(uname -m))."
    exit 1
fi

SUDO=""
if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    if command -v sudo >/dev/null 2>&1; then
        SUDO="sudo"
    else
        err "Please run as root or install sudo."
        exit 1
    fi
fi

log "Checking system resources..."
TOTAL_RAM_GB="$(awk '/MemTotal/ {printf "%.0f", $2/1024/1024}' /proc/meminfo)"
CPU_CORES="$(nproc)"
FREE_DISK_GB="$(df -BG --output=avail "$HOME" | tail -n1 | tr -dc '0-9')"
log "Detected: ${CPU_CORES} vCPU | ${TOTAL_RAM_GB} GB RAM | ${FREE_DISK_GB} GB free disk in \$HOME"

if (( FREE_DISK_GB < 240 )); then
    warn "Free disk space is ${FREE_DISK_GB} GB (< 240 GB). ArrowOS 13.1 + out/ typically needs 240-300 GB!"
    warn "Consider attaching an extra volume or setting ROM_DIR to a larger mount point."
fi

log "Installing AOSP / ArrowOS build dependencies..."
$SUDO apt-get update -y
BASE_PKGS=(
    bc bison build-essential ccache curl flex g++-multilib gcc-multilib
    git git-lfs gnupg gperf imagemagick lib32readline-dev lib32z1-dev
    libelf-dev liblz4-tool libsdl1.2-dev libssl-dev libxml2 libxml2-utils
    lzop pngcrush python3 python3-pip rsync schedtool squashfs-tools
    tmux unzip wget xsltproc zip zlib1g-dev openjdk-11-jdk
)
$SUDO apt-get install -y "${BASE_PKGS[@]}"

# Ubuntu 20.04 / 22.04 / 24.04 compatibility packages
for opt_pkg in python-is-python3 lib32ncurses5-dev lib32ncurses-dev libncurses5 libncurses5-dev libncurses-dev libtinfo5; do
    if apt-cache show "$opt_pkg" >/dev/null 2>&1; then
        $SUDO apt-get install -y "$opt_pkg" || true
    fi
done

git lfs install || true

# Install Google repo tool
if ! command -v repo >/dev/null 2>&1; then
    log "Installing repo tool to /usr/local/bin/repo..."
    $SUDO curl -fsSL https://storage.googleapis.com/git-repo-downloads/repo -o /usr/local/bin/repo
    $SUDO chmod a+rx /usr/local/bin/repo
else
    log "repo tool already installed: $(command -v repo)"
fi

# Configure Swap automatically for 16GB RAM VPS (prevents Soong/R8/ld OOM)
CURRENT_SWAP_GB="$(awk '/SwapTotal/ {printf "%.0f", $2/1024/1024}' /proc/meminfo)"
if (( TOTAL_RAM_GB <= 20 && CURRENT_SWAP_GB < 16 )); then
    log "RAM is ${TOTAL_RAM_GB} GB and swap is ${CURRENT_SWAP_GB} GB. Creating ${SWAP_SIZE_GB} GB swap at ${SWAP_FILE}..."
    if [[ ! -f "$SWAP_FILE" ]]; then
        $SUDO fallocate -l "${SWAP_SIZE_GB}G" "$SWAP_FILE" || $SUDO dd if=/dev/zero of="$SWAP_FILE" bs=1M count="$((SWAP_SIZE_GB * 1024))" status=progress
        $SUDO chmod 600 "$SWAP_FILE"
        $SUDO mkswap "$SWAP_FILE"
        $SUDO swapon "$SWAP_FILE"
        if ! grep -q "^${SWAP_FILE} " /etc/fstab; then
            echo "${SWAP_FILE} none swap sw 0 0" | $SUDO tee -a /etc/fstab >/dev/null
        fi
        $SUDO sysctl -w vm.swappiness=20 || true
        log "Swap enabled successfully!"
    else
        warn "${SWAP_FILE} already exists; ensuring it is active..."
        $SUDO swapon "$SWAP_FILE" || true
    fi
else
    log "Memory + swap looks good (${TOTAL_RAM_GB} GB RAM + ${CURRENT_SWAP_GB} GB swap)."
fi

# Ensure git identity exists (required by repo init)
if ! git config --global user.name >/dev/null 2>&1; then
    git config --global user.name "${GIT_USER_NAME:-Sidikkkkk}"
    log "Configured git user.name=$(git config --global user.name)"
fi
if ! git config --global user.email >/dev/null 2>&1; then
    git config --global user.email "${GIT_USER_EMAIL:-sidikkkkk@users.noreply.github.com}"
    log "Configured git user.email=$(git config --global user.email)"
fi
git config --global color.ui true

log "Setup complete! Next step:"
echo "  tmux new -s arrow"
echo "  ./build.sh"
