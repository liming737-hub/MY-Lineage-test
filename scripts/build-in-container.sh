#!/usr/bin/env bash
set -uo pipefail

ROOT=/android
ARTIFACTS=/artifacts
REPORT="$ARTIFACTS/build-report.txt"
mkdir -p "$ROOT" "$ARTIFACTS"
: > "$REPORT"

export DEBIAN_FRONTEND=noninteractive
export TZ=UTC
export ANDROID_ROOT="$ROOT"
export RCLONE_REMOTE="${RCLONE_REMOTE:-gpan}"
export RUN_ID="${RUN_ID:-manual}"

log() {
  printf '%s\n' "$*" | tee -a "$REPORT"
}

fail() {
  log "=== build probe FAILED: $*"
  exit 1
}

log "=== installing LOS20 build packages"
apt-get update || fail "apt-get update failed"
apt-get install -y --no-install-recommends \
  bc bison build-essential ccache curl erofs-utils flex g++-multilib gcc-multilib \
  git git-lfs gnupg gperf imagemagick kmod protobuf-compiler python3-protobuf \
  lib32readline-dev lib32z1-dev libdw-dev libelf-dev libgnutls28-dev lz4 \
  libsdl1.2-dev libssl-dev libxml2 libxml2-utils lzop pngcrush rsync schedtool \
  squashfs-tools xsltproc xxd zip zlib1g-dev zstd \
  lib32ncurses5-dev libncurses5 libncurses5-dev || fail "package install failed"

log "=== restoring source snapshot"
bash /scripts/checkpoint.sh restore-source || fail "source restore failed"

if [ "${RESTORE_OUT:-false}" = true ]; then
  log "=== restoring out checkpoint"
  bash /scripts/checkpoint.sh restore-out || fail "out restore failed"
fi

log "=== state after restore"
df -h / | tee -a "$REPORT"
free -h | tee -a "$REPORT"

build_rc=0
MODE="${RUN_MODE:-dry-run}"

if [ "$MODE" = incremental-check ]; then
  cd "$ROOT"
  . build/envsetup.sh
  lunch lineage_xpeng-userdebug || fail "lunch failed"

  log "=== first small target build"
  m -j2 libbase 2>&1 | tee -a "$REPORT" || fail "first libbase build failed"

  log "=== uploading out checkpoint"
  bash /scripts/checkpoint.sh upload-out || fail "out checkpoint upload failed"

  log "=== wiping local out"
  rm -rf "$ROOT/out"

  log "=== restoring out checkpoint"
  bash /scripts/checkpoint.sh restore-out || fail "out checkpoint restore failed"

  log "=== second small target build"
  m -j2 libbase 2>&1 | tee "$ARTIFACTS/incremental-second.log" || fail "second libbase build failed"

  if grep -q "no work to do" "$ARTIFACTS/incremental-second.log"; then
    log "incremental_no_work=yes"
  else
    log "incremental_no_work=no"
  fi
  log "=== state after incremental check"
  df -h / | tee -a "$REPORT"
  free -h | tee -a "$REPORT"
  du -sh "$ROOT/out" 2>/dev/null | tee -a "$REPORT" || true
elif [ "${RUN_BUILD:-false}" = true ]; then
  log "=== starting bounded bacon build"
  cd "$ROOT"
  . build/envsetup.sh
  lunch lineage_xpeng-userdebug || fail "lunch failed"
  timeout "${MAX_BUILD_MINUTES:-240}m" bash -c 'm -j"${JOBS:-2}" bacon' || build_rc=$?
  log "build_rc=$build_rc"
  log "=== state after build"
  df -h / | tee -a "$REPORT"
  free -h | tee -a "$REPORT"
  du -sh "$ROOT/out" 2>/dev/null | tee -a "$REPORT" || true

  log "=== uploading out checkpoint"
  bash /scripts/checkpoint.sh upload-out || fail "out checkpoint upload failed"

  if [ "$build_rc" -eq 0 ]; then
    shopt -s nullglob
    for zip in "$ROOT"/out/target/product/xpeng/lineage-20.0-*-UNOFFICIAL-xpeng.zip; do
      rclone copyto "$zip" "$RCLONE_REMOTE:los20-xpeng-ci/releases/$(basename "$zip")" --retries=3 || true
      log "uploaded release: $(basename "$zip")"
    done
  fi
else
  log "=== dry run: skipping bacon"
fi

log "checkpoint_build_result=$build_rc"
exit "$build_rc"
