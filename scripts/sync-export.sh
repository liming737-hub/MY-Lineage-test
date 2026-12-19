#!/usr/bin/env bash
set -uo pipefail

ROOT=/android
ARTIFACTS=/artifacts
REPORT="$ARTIFACTS/sync-export-report.txt"
mkdir -p "$ROOT" "$ARTIFACTS"
: > "$REPORT"

export DEBIAN_FRONTEND=noninteractive
export TZ=UTC

log() {
  printf '%s\n' "$*" | tee -a "$REPORT"
}

fail() {
  log "=== sync export FAILED: $*"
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
repo sync -c -j8 --force-sync --no-clone-bundle --no-tags --optimized-fetch >> "$ARTIFACTS/repo-sync.log" 2>&1
sync_rc=$?
sync_end=$(date +%s)
[ "$sync_rc" -eq 0 ] || fail "repo sync failed rc=$sync_rc (see repo-sync.log)"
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

log "=== compressing source snapshot"
archive_start=$(date +%s)
tar -C "$ROOT" --format=pax --exclude='./out' -cf - . \
  | zstd -T4 -1 -q -c > "$ARTIFACTS/source-v1.tar.zst"
archive_end=$(date +%s)
archive_bytes=$(stat -c%s "$ARTIFACTS/source-v1.tar.zst")
log "source_tar_zstd_bytes=$archive_bytes"
log "compress_seconds=$((archive_end-archive_start))"
log "sync_export_result=ok"
