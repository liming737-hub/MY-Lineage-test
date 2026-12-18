#!/usr/bin/env bash
set -uo pipefail

ROOT=/android
ARTIFACTS=/artifacts
REPORT="$ARTIFACTS/seed-report.txt"
mkdir -p "$ROOT" "$ARTIFACTS"
: > "$REPORT"

export DEBIAN_FRONTEND=noninteractive
export TZ=UTC
export ANDROID_ROOT="$ROOT"
export RCLONE_REMOTE="${RCLONE_REMOTE:-gpan}"

log() {
  printf '%s\n' "$*" | tee -a "$REPORT"
}

fail() {
  log "=== source seed FAILED: $*"
  exit 1
}

log "=== installing sync tools"
apt-get update || fail "apt-get update failed"
apt-get install -y --no-install-recommends \
  git git-lfs curl ca-certificates python3 xz-utils zstd rsync \
  || fail "package install failed"

curl -fsSL https://storage.googleapis.com/git-repo-downloads/repo -o /usr/local/bin/repo \
  || fail "repo download failed"
chmod a+x /usr/local/bin/repo

log "=== repo init lineage-20.0"
cd "$ROOT"
git config --global user.name "lineage-ci"
git config --global user.email "lineage-ci@example.invalid"
git config --global color.ui false

repo init -u https://github.com/LineageOS/android.git \
  -b lineage-20.0 --git-lfs --depth=1 -g default,-darwin || fail "repo init failed"

mkdir -p .repo/local_manifests
cp /manifests/xpeng.xml .repo/local_manifests/xpeng.xml

log "=== repo sync"
sync_start=$(date +%s)
(
  while :; do
    sleep 60
    avail=$(df -BG --output=avail / | tail -n 1 | tr -dc '0-9')
    msg="=== sync watchdog $(date -u +%H:%M:%S) free=${avail}G"
    log "$msg"
    if [ "${avail:-0}" -lt 8 ]; then
      log "=== under 8G free; stopping sync"
      pkill -f "repo sync" || true
    fi
  done
) &
WATCH=$!
sync_rc=0
repo sync -c -j8 --force-sync --no-clone-bundle --no-tags --optimized-fetch || sync_rc=$?
kill "$WATCH" 2>/dev/null || true
sync_end=$(date +%s)
[ "$sync_rc" -eq 0 ] || fail "repo sync failed rc=$sync_rc"
log "sync_seconds=$((sync_end-sync_start))"

log "=== cleanup git metadata and unused prebuilts"
rm -rf .repo
find . -type d -name .git -prune -exec rm -rf {} + 2>/dev/null || true
rm -rf pdk
rm -rf prebuilts/*/darwin-x86 prebuilts/*/*/darwin-x86 2>/dev/null || true
rm -rf prebuilts/*/windows* prebuilts/*/*/windows* 2>/dev/null || true
rm -rf prebuilts/qemu-kernel prebuilts/android-emulator 2>/dev/null || true

missing=0
for f in \
  build/envsetup.sh \
  device/motorola/xpeng/lineage_xpeng.mk \
  device/motorola/xpeng/device.mk \
  device/motorola/xpeng/BoardConfig.mk \
  device/motorola/sm7325-common/common.mk \
  device/motorola/sm7325-common/BoardConfigCommon.mk \
  kernel/motorola/sm7325/arch/arm64/configs/vendor/lahaina-qgki_defconfig \
  hardware/motorola/MotoActions \
  system/qcom \
  vendor/motorola/xpeng/xpeng-vendor.mk \
  vendor/motorola/sm7325-common/sm7325-common-vendor.mk; do
  if [ ! -e "$f" ]; then
    log "MISSING $f"
    missing=1
  fi
done
[ "$missing" -eq 0 ] || fail "required source paths missing"

clean_bytes=$(du -sb "$ROOT" | cut -f1)
clean_files=$(find "$ROOT" -type f 2>/dev/null | wc -l)
log "tree_bytes_after_cleanup=$clean_bytes"
log "file_count_after_cleanup=$clean_files"
df -h / | tee -a "$REPORT"

log "=== uploading source snapshot"
up_start=$(date +%s)
bash /scripts/checkpoint.sh upload-source || fail "source snapshot upload failed"
up_end=$(date +%s)
log "source_upload_seconds=$((up_end-up_start))"
log "source_seed_result=ok"
