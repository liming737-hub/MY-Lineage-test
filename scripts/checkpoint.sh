#!/usr/bin/env bash
set -euo pipefail

REMOTE="${RCLONE_REMOTE:-gpan}"
BASE="${CHECKPOINT_BASE:-los20-xpeng-ci}"
ANDROID_ROOT="${ANDROID_ROOT:-/android}"
RUN_ID="${RUN_ID:-manual}"

source_key() { printf '%s:%s/source/source-v1.tar.zst' "$REMOTE" "$BASE"; }
out_key() { printf '%s:%s/checkpoints/out-%s.tar.zst' "$REMOTE" "$BASE" "$RUN_ID"; }
log() { printf '=== [checkpoint] %s\n' "$*"; }

upload_source() {
  local key tmp
  key="$(source_key)"
  tmp="${key}.tmp"
  log "upload source snapshot -> $key"
  tar -C "$ANDROID_ROOT" --format=pax --exclude='./out' -cf - . \
    | zstd -T4 -1 -q -c \
    | rclone rcat "$tmp" --transfers=1 --retries=20 --low-level-retries=20 --drive-chunk-size=64M
  rclone moveto "$tmp" "$key" --retries=20 --low-level-retries=20
  log "source snapshot uploaded"
}

restore_source() {
  local key
  key="$(source_key)"
  log "restore source snapshot <- $key"
  rclone cat "$key" --retries=20 --low-level-retries=20 \
    | zstd -d -q -c \
    | tar -C "$ANDROID_ROOT" -xf -
  log "source snapshot restored"
}

upload_out() {
  local key tmp
  key="$(out_key)"
  tmp="${key}.tmp"
  log "upload out checkpoint -> $key"
  tar -C "$ANDROID_ROOT" --format=pax -cf - out \
    | zstd -T4 -1 -q -c \
    | rclone rcat "$tmp" --transfers=1 --retries=20 --low-level-retries=20 --drive-chunk-size=64M
  rclone moveto "$tmp" "$key" --retries=20 --low-level-retries=20
  log "out checkpoint uploaded"
}

restore_out() {
  local key
  key="$(out_key)"
  log "restore out checkpoint <- $key"
  rclone cat "$key" --retries=20 --low-level-retries=20 \
    | zstd -d -q -c \
    | tar -C "$ANDROID_ROOT" -xf -
  log "out checkpoint restored"
}

exists() {
  if rclone stat "$1" >/dev/null 2>&1; then
    echo present
  else
    echo absent
  fi
}

case "${1:-}" in
  upload-source) upload_source ;;
  restore-source) restore_source ;;
  upload-out) upload_out ;;
  restore-out) restore_out ;;
  exists-source) exists "$(source_key)" ;;
  exists-out) exists "$(out_key)" ;;
  *)
    echo "usage: $0 {upload-source|restore-source|upload-out|restore-out|exists-source|exists-out}" >&2
    exit 2
    ;;
esac
