#!/usr/bin/env bash
# Runs inside ubuntu:20.04 on the GitHub-hosted runner.
# Intentionally writes only compact stage/heartbeat lines to fd 3; the noisy
# repo output stays in /artifacts/sync-probe.log.
set -eo pipefail

mkdir -p /artifacts
exec 3>&1
exec >> /artifacts/sync-probe.log 2>&1

stage() {
  echo
  echo "########## $* ##########"
  echo "=== stage: $* $(date -u +%H:%M:%S) free=$(df -BG --output=avail / | tail -n 1 | tr -d ' ')" >&3
}

report() {
  echo "$*" | tee -a /artifacts/sync-report.txt
}

on_exit() {
  rc=$?
  echo "=== sync-probe.sh exited $rc at $(date -u +%H:%M:%S)" >&3
  {
    echo "sync_probe_exit_code=$rc"
    echo "time_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo
    echo "disk:"
    df -h / || true
    echo
    echo "last 160 lines of sync-probe.log:"
    tail -n 160 /artifacts/sync-probe.log 2>/dev/null || true
  } > /artifacts/diagnostics.txt
  rm -f /artifacts/sync-probe.log
  chmod -R a+rX /artifacts 2>/dev/null || true
}
trap on_exit EXIT

stage "install repo sync tools"
export DEBIAN_FRONTEND=noninteractive
export TZ=UTC
apt-get update
apt-get install -y --no-install-recommends \
  git git-lfs curl ca-certificates python3 xz-utils zstd rsync

curl -fsSL https://storage.googleapis.com/git-repo-downloads/repo -o /usr/local/bin/repo
chmod a+x /usr/local/bin/repo
repo --version | head -n 3

stage "repo init lineage-20.0 plus xpeng local manifest"
mkdir -p /android
cd /android
git config --global user.name "lineage-probe"
git config --global user.email "lineage-probe@example.invalid"
git config --global color.ui false

repo init \
  -u https://github.com/LineageOS/android.git \
  -b lineage-20.0 \
  --git-lfs \
  --depth=1 \
  -g default,-darwin

mkdir -p .repo/local_manifests
cat > .repo/local_manifests/xpeng.xml <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<manifest>
  <remote name="lineage" fetch="https://github.com/LineageOS" />
  <remote name="muppets" fetch="https://github.com/TheMuppets" />

  <project path="device/motorola/xpeng" name="android_device_motorola_xpeng" remote="lineage" revision="84f580698758929231b25aeb1fc908bc9a4f2bab" upstream="lineage-20" clone-depth="1" />
  <project path="device/motorola/sm7325-common" name="android_device_motorola_sm7325-common" remote="lineage" revision="956208ac906f6cc88b094b98ddf7eaab9d18fa9d" upstream="lineage-20" clone-depth="1" />
  <project path="kernel/motorola/sm7325" name="android_kernel_motorola_sm7325" remote="lineage" revision="d2f2552c6df6300fc8bd9cda64b0f0cbb0abdc8c" upstream="lineage-20" clone-depth="1" />
  <project path="hardware/motorola" name="android_hardware_motorola" remote="lineage" revision="42a4d5f2097cbce932551ef104c8c2eb75e96582" upstream="lineage-20" clone-depth="1" />
  <project path="system/qcom" name="android_system_qcom" remote="lineage" revision="ddd4779b4684d61dd63a6e71f3be00820ea831fd" upstream="lineage-20" clone-depth="1" />
  <project path="vendor/motorola/xpeng" name="proprietary_vendor_motorola_xpeng" remote="muppets" revision="1855d4c8f8c76e3f3379d55433a7df972f1a10a0" upstream="lineage-20" clone-depth="1" />
  <project path="vendor/motorola/sm7325-common" name="proprietary_vendor_motorola_sm7325-common" remote="muppets" revision="c156a65fb4af1d24e4fd3843c7e5e472f16aaba2" upstream="lineage-20" clone-depth="1" />
</manifest>
XML
cp .repo/local_manifests/xpeng.xml /artifacts/xpeng-local-manifest.xml
echo "=== xpeng local manifest"
cat .repo/local_manifests/xpeng.xml

stage "repo sync"
sync_start=$(date +%s)
( while :; do
    sleep 60
    avail=$(df -BG --output=avail / | tail -n 1 | tr -dc '0-9')
    msg="=== sync watchdog $(date -u +%H:%M:%S) free=${avail}G"
    echo "$msg"
    echo "$msg" >&3
    if [ "${avail:-0}" -lt 8 ]; then
      echo "=== under 8G free during sync; stopping so diagnostics survive" >&3
      df -h /
      du -sh /android 2>/dev/null || true
      pkill -f "repo sync" || true
    fi
  done ) &
WATCH=$!
sync_rc=0
repo sync -c -j8 --force-sync --no-clone-bundle --no-tags --optimized-fetch || sync_rc=$?
kill "$WATCH" 2>/dev/null || true
sync_end=$(date +%s)
if [ "$sync_rc" -ne 0 ]; then
  report "sync_status=failed rc=$sync_rc seconds=$((sync_end-sync_start))"
  exit "$sync_rc"
fi
report "sync_status=ok seconds=$((sync_end-sync_start))"

stage "measure synced tree"
repo manifest -r -o /artifacts/pinned-manifest.xml || true
android_bytes=$(du -sb /android | cut -f1)
repo_bytes=$(du -sb /android/.repo 2>/dev/null | cut -f1 || echo 0)
files_count=$(find /android -type f 2>/dev/null | wc -l)
report "tree_bytes_with_repo=$android_bytes"
report "repo_metadata_bytes=$repo_bytes"
report "file_count_before_cleanup=$files_count"
report "disk_after_sync=$(df -h / | awk 'NR==2{print "size="$2" used="$3" avail="$4" use%="$5}')"

echo "=== biggest directories immediately after sync"
du -sh /android/* 2>/dev/null | sort -h | tail -n 15 || true

stage "drop git metadata and unused prebuilts"
rm -rf /android/.repo
find /android -type d -name .git -prune -exec rm -rf {} + 2>/dev/null || true
rm -rf /android/pdk
rm -rf /android/prebuilts/*/darwin-x86 /android/prebuilts/*/*/darwin-x86 2>/dev/null || true
rm -rf /android/prebuilts/*/windows* /android/prebuilts/*/*/windows* 2>/dev/null || true
rm -rf /android/prebuilts/qemu-kernel /android/prebuilts/android-emulator 2>/dev/null || true

clean_bytes=$(du -sb /android | cut -f1)
clean_files=$(find /android -type f 2>/dev/null | wc -l)
report "tree_bytes_after_cleanup=$clean_bytes"
report "file_count_after_cleanup=$clean_files"
report "disk_after_cleanup=$(df -h / | awk 'NR==2{print "size="$2" used="$3" avail="$4" use%="$5}')"

echo "=== biggest directories after cleanup"
du -sh /android/* 2>/dev/null | sort -h | tail -n 15 || true

stage "check xpeng trees landed"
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
  if [ -e "$f" ]; then
    echo "HAVE $f"
  else
    echo "MISSING $f"
    missing=1
  fi
done
report "required_files_missing=$missing"
if [ "$missing" -ne 0 ]; then
  exit 1
fi

stage "archive sizing"
# Stream the compressed archive into wc instead of materializing it. The probe
# needs the compressed byte count, but writing another tens-of-GB file would
# distort the disk measurement and could fill the runner.
archive_start=$(date +%s)
archive_bytes=$(tar -C /android --exclude='./out' -cf - . 2>/dev/null | zstd -T4 -1 -q -c | wc -c)
archive_end=$(date +%s)
report "source_tar_zstd_level1_bytes=$archive_bytes compress_seconds=$((archive_end-archive_start))"

stage "sync probe complete"
report "sync_probe_complete=yes"
