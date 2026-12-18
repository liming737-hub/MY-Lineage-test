#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUNNER_TMP="${RUNNER_TEMP:-/tmp}"
TEST_ROOT="$RUNNER_TMP/checkpoint-probe"
REPORT="$RUNNER_TMP/checkpoint-probe-report.txt"
SIZE_MB="${PROBE_SIZE_MB:-1024}"
RUN_ID="${GITHUB_RUN_ID:-local}"

fail() {
  printf '=== checkpoint-probe FAILED: %s\n' "$*" | tee -a "$REPORT"
  exit 1
}

case "$SIZE_MB" in ''|*[!0-9]*) fail "invalid PROBE_SIZE_MB=$SIZE_MB";; esac
[ "$SIZE_MB" -ge 64 ] || fail "use at least 64 MiB"

rm -rf "$TEST_ROOT"
mkdir -p "$TEST_ROOT/out"
: > "$REPORT"

echo "=== creating synthetic tree (${SIZE_MB} MiB)" | tee -a "$REPORT"
dd if=/dev/urandom of="$TEST_ROOT/out/random.bin" bs=1M count="$SIZE_MB" status=none \
  || fail "dd failed"
printf 'checkpoint probe metadata\n' > "$TEST_ROOT/out/meta.txt"
touch -d @1700000000 "$TEST_ROOT/out/meta.txt"
ln -s meta.txt "$TEST_ROOT/out/meta.link"

manifest() {
  find "$TEST_ROOT/out" -printf '%P|%y|%s|%T@|%l\n' | LC_ALL=C sort
}
manifest > "$TEST_ROOT/manifest.before"

src_bytes=$(du -sb "$TEST_ROOT/out" | cut -f1)
echo "source_bytes=$src_bytes" | tee -a "$REPORT"

export ANDROID_ROOT="$TEST_ROOT"
export RUN_ID="probe-${RUN_ID}"

echo "=== uploading via checkpoint pipeline" | tee -a "$REPORT"
up_start=$(date +%s)
bash "$SCRIPT_DIR/checkpoint.sh" upload-out >> "$REPORT" 2>&1 || fail "upload-out failed"
up_end=$(date +%s)
upload_seconds=$((up_end - up_start))
echo "upload_seconds=$upload_seconds" | tee -a "$REPORT"

rm -rf "$TEST_ROOT/out" || fail "local delete failed"
if [ -e "$TEST_ROOT/out" ]; then fail "local tree still present"; fi

echo "=== restoring via checkpoint pipeline" | tee -a "$REPORT"
down_start=$(date +%s)
bash "$SCRIPT_DIR/checkpoint.sh" restore-out >> "$REPORT" 2>&1 || fail "restore-out failed"
down_end=$(date +%s)
download_seconds=$((down_end - down_start))
echo "download_seconds=$download_seconds" | tee -a "$REPORT"

manifest > "$TEST_ROOT/manifest.after"
if diff -q "$TEST_ROOT/manifest.before" "$TEST_ROOT/manifest.after" >/dev/null; then
  manifest_match=yes
else
  manifest_match=no
  { echo "=== manifest diff"; diff -u "$TEST_ROOT/manifest.before" "$TEST_ROOT/manifest.after" || true; } >> "$REPORT"
fi

restored_bytes=$(du -sb "$TEST_ROOT/out" | cut -f1)
echo "restored_bytes=$restored_bytes" | tee -a "$REPORT"

result=failed
if [ "$manifest_match" = yes ] && [ "$restored_bytes" = "$src_bytes" ]; then
  result=ok
fi
echo "manifest_match=$manifest_match" | tee -a "$REPORT"
echo "checkpoint_probe_result=$result" | tee -a "$REPORT"

rm -rf "$TEST_ROOT"
[ "$result" = ok ] || fail "round-trip verification failed"
