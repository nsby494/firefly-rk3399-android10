#!/usr/bin/env bash
# Prepare / launch a Docker build container for Firefly RK3399 Android 10 SDK on Synology x86 DSM.
# Run via SSH on the Synology NAS (NOT on macOS).
#
# Usage:
#   ./synology-docker.sh check                 # read-only resource & capability check
#   ./synology-docker.sh start [mount_path]    # launch Ubuntu 18.04 build container
#   ./synology-docker.sh enter                 # exec bash into running container
#
# Recommended NAS specs: x86_64, >=32 GB RAM, >=500 GB free on SSD/NVMe volume, Container Manager installed.

set -euo pipefail
ACTION="${1:-check}"
CONTAINER="firefly-aosp10"
IMAGE="${IMAGE:-ubuntu:18.04}"
MOUNT="${2:-/volume1/aosp}"

need() { command -v "$1" >/dev/null 2>&1 || { echo "MISSING: $1" >&2; return 1; }; }

do_check() {
  echo "=== Synology x86 build-host check ==="
  echo "-- arch / kernel --"
  uname -m; uname -r
  echo "-- CPU --"
  getconf _NPROCESSORS_ONLN 2>/dev/null || nproc
  grep -m1 'model name' /proc/cpuinfo 2>/dev/null || sysctl -n hw.model 2>/dev/null || true
  echo "-- Memory (MB) --"
  if command -v free >/dev/null 2>&1; then
    free -m
  elif [ -r /proc/meminfo ]; then
    awk '/MemTotal/{print int($2/1024)" MB total"}' /proc/meminfo
  else
    sysctl -n hw.memsize 2>/dev/null | awk '{print int($1/1048576)" MB total"}' || true
  fi
  echo "-- Disk /volume1 --"
  df -h /volume1 2>/dev/null || true
  echo "-- Inode /volume1 --"
  df -i /volume1 2>/dev/null || true
  echo "-- Docker --"
  if need docker; then
    docker info 2>&1 | grep -iE 'Storage Driver|swap|Kernel Version|Operating System' || true
  else
    echo "Install Container Manager (Docker) from Package Center first."
  fi
  echo "-- sysctl --"
  sysctl fs.inotify.max_user_watches vm.swappiness 2>/dev/null || true
  echo
  echo "Gate: RAM >= 32GB, free SSD space >= 500GB, Docker storage driver overlay2 preferred."
  echo "AOSP 10 needs ~150GB out + ~40-60GB source + ccache; 16GB RAM requires >=16GB swap and low -j."
}

do_start() {
  need docker
  if docker ps -a --format '{{.Names}}' | grep -qx "$CONTAINER"; then
    echo "Container '$CONTAINER' already exists; use: docker start $CONTAINER && ./synology-docker.sh enter"
    exit 0
  fi
  mkdir -p "$MOUNT"
  # Reserve DSM system memory (1.5GB or 10%) + 2GB headroom
  TOTAL_MB=$(awk '/MemTotal/{print int($2/1024)}' /proc/meminfo)
  RESERVE_MB=$(( TOTAL_MB / 10 + 2048 ))
  LIMIT_MB=$(( TOTAL_MB - RESERVE_MB ))
  [ "$LIMIT_MB" -gt 4096 ] || { echo "ERROR: only ${LIMIT_MB}MB allocatable; >=32GB RAM strongly recommended" >&2; exit 1; }
  echo "Starting $CONTAINER (memory=${LIMIT_MB}m, mount=$MOUNT, image=$IMAGE)"
  docker run -dit --name "$CONTAINER" \
    --memory="${LIMIT_MB}m" \
    --tmpfs /tmp:exec,size=8g \
    --shm-size=4g \
    -v "$MOUNT:/src:rw" \
    -w /src \
    "$IMAGE" /bin/bash
  echo
  echo "Next steps inside container:"
  echo "  ./synology-docker.sh enter"
  echo "  apt-get update && apt-get install -y git-core gnupg flex bison gperf build-essential zip curl \\"
  echo "    zlib1g-dev libc6-dev-i386 libncurses5 lib32ncurses5-dev lib32z1-dev libssl-dev \\"
  echo "    x11proto-core-dev libx11-dev libgl1-mesa-dev libxml2-utils xsltproc unzip \\"
  echo "    fontconfig schedtool lzop g++-multilib gcc-multilib openjdk-8-jdk python3"
  echo "  # Put Firefly-RK3399_Android10.0_git_20211222.7z under /src (local volume, NOT SMB/NFS mount)"
  echo "  # Build with: make -j\$(nproc --ignore=1)   (lower -j if OOM)"
  echo
  echo "DSM host notes (run once via SSH as root if needed):"
  echo "  echo fs.inotify.max_user_watches=524288 >> /etc/sysctl.conf && sysctl -p"
  echo "  sysctl -w vm.swappiness=10"
}

do_enter() {
  need docker
  docker exec -it "$CONTAINER" /bin/bash
}

case "$ACTION" in
  check) do_check ;;
  start) do_start "${2:-/volume1/aosp}" ;;
  enter) do_enter ;;
  *) echo "Usage: $0 {check|start [mount_path]|enter}" >&2; exit 1 ;;
esac
