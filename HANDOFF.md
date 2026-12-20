# HANDOFF — LOS20 xpeng GitHub Actions experiment

This repository is the handoff point for continuing the LineageOS 20 / Motorola `xpeng` build experiment.

## 1. Mission

Goal: determine whether a **free public GitHub Actions runner** can build LineageOS 20 (`lineage-20.0`, Android 13) for Motorola `xpeng` / Edge S30 `XT2175-2`, using Google Drive or OneDrive as checkpoint/object storage because the hosted runner is ephemeral and has limited disk/time.

Important context:

- Official LOS20 xpeng nightlies are effectively unavailable/lost, so self-building is the practical path for LOS20.
- LOS18/LOS19 are not viable shortcuts: there is no xpeng device support before `lineage-20`.
- The experiment should stay vanilla-first: `lineage_xpeng-userdebug`, no Magisk/GApps/customization until a base build works.

## 2. Repository layout

Current files:

- `.github/workflows/probe.yml` — runner/cloud-storage probe and optional LOS20 repo-sync probe.
- `scripts/sync-probe.sh` — Ubuntu 20.04 container script used by the sync probe.
- `README.md` — short experiment notes.
- `HANDOFF.md` — this document.

Commits at handoff time:

```text
bf05d45 Fix rclone environment collisions in probe
092a300 Add runner and cloud storage probe workflow
7a1403a Create blank.yml
534ef6b Initial commit
```

## 3. Secrets and authentication

### GitHub Actions secret

Required repository secret:

```text
RCLONE_CONFIG
```

It contains a complete rclone configuration with two remotes:

- `gpan:` — Google Drive, 5 TiB quota, currently the preferred backend.
- `onedrive:` — OneDrive Business, 5 TiB quota, slower and should be treated as fallback.

Do **not** commit the config or any token values to this repository.

Important rclone/GitHub Actions detail:

- The workflow intentionally maps the secret to `SECRET_RCLONE_CONFIG`, not `RCLONE_CONFIG`.
- Do not rename it back to `RCLONE_*`: rclone interprets `RCLONE_*` environment variables as its own flags/config keys. The first failed run was caused by `RCLONE_VERSION` being parsed as `--version`.
- Likewise, the workflow uses `TOOL_RCLONE_VERSION` instead of `RCLONE_VERSION`.

### User-provided credentials

During setup, full OAuth/rclone credential material was pasted into chat. Treat those values as compromised and rotate/revoke them after the experiment if they are still needed elsewhere.

No PAT, OAuth token, refresh token, client secret, signing key, or CF credential belongs in this repository or in this document.

## 4. Measured probe results

Probe run:

```text
https://github.com/liming737-hub/MY-Lineage-test/actions/runs/50121274046
```

Measured GitHub-hosted runner:

```text
vCPU:       4
RAM:        15 GiB total + about 2 GiB swap
Disk:       145G root filesystem
Host OS:    Ubuntu 26.04.1 LTS
After cleanup: about 128G available
```

Cloud storage speed **from the GitHub Actions runner**, not from a local machine in China.

Latest measurement (run `50127736402`, 64 MiB test file) is authoritative because it reflects current repo/Actions state:

| Remote | Upload | Download | Test size | Recommendation |
|---|---:|---:|---:|---|
| `gpan:` Google Drive | 19.18 MiB/s | 19.07 MiB/s | 64 MiB | **Preferred checkpoint backend** |
| `onedrive:` OneDrive | 3.97 MiB/s | 6.88 MiB/s | 64 MiB | Too slow for large frequent checkpoints |

Earlier baseline from run `50121274046` (256 MiB test file) for reference only:

| Remote | Upload | Download |
|---|---:|---:|
| `gpan:` Google Drive | 33.81 MiB/s | 100.29 MiB/s |
| `onedrive:` OneDrive | 6.13 MiB/s | 22.82 MiB/s |

The download side varies a lot between runs; plan checkpoint timing with the conservative ~19 MiB/s figure, not 100 MiB/s.

Quota checks also succeeded for both remotes:

- OneDrive Business: about 5 TiB total, about 1.1 TiB used.
- Google Drive: about 5 TiB total, about 12 GiB used.

The probe workflow does **not** list private root folders; it only creates/tests under:

```text
<remote>:los20-xpeng-ci/probe/
```

## 5. LOS20 xpeng source matrix

Main manifest:

```text
repo init -u https://github.com/LineageOS/android.git \
  -b lineage-20.0 --git-lfs --depth=1 -g default,-darwin
```

Local manifest currently lives inline in `scripts/sync-probe.sh` and is copied to:

```text
repo: .repo/local_manifests/xpeng.xml
artifact: artifacts/xpeng-local-manifest.xml
```

Pinned project revisions used by the probe:

| Path | Repository | Revision |
|---|---|---|
| `device/motorola/xpeng` | `LineageOS/android_device_motorola_xpeng` | `84f580698758929231b25aeb1fc908bc9a4f2bab` |
| `device/motorola/sm7325-common` | `LineageOS/android_device_motorola_sm7325-common` | `956208ac906f6cc88b094b98ddf7eaab9d18fa9d` |
| `kernel/motorola/sm7325` | `LineageOS/android_kernel_motorola_sm7325` | `d2f2552c6df6300fc8bd9cda64b0f0cbb0abdc8c` |
| `hardware/motorola` | `LineageOS/android_hardware_motorola` | `42a4d5f2097cbce932551ef104c8c2eb75e96582` |
| `system/qcom` | `LineageOS/android_system_qcom` | `ddd4779b4684d61dd63a6e71f3be00820ea831fd` |
| `vendor/motorola/xpeng` | `TheMuppets/proprietary_vendor_motorola_xpeng` | `1855d4c8f8c76e3f3379d55433a7df972f1a10a0` |
| `vendor/motorola/sm7325-common` | `TheMuppets/proprietary_vendor_motorola_sm7325-common` | `c156a65fb4af1d24e4fd3843c7e5e472f16aaba2` |

Important dependency note:

- `device/motorola/xpeng` depends on `device/motorola/sm7325-common`.
- `sm7325-common` depends on `kernel/motorola/sm7325` and `hardware/motorola`.
- `hardware/motorola` depends on `system/qcom`; this was easy to miss and is explicitly included above.
- Vendor blobs come from TheMuppets `lineage-20` branches, so no device extraction step is needed for the first vanilla attempt.

Target product/lunch target:

```text
lunch lineage_xpeng-userdebug
```

Expected final artifact pattern to verify after build:

```text
out/target/product/xpeng/lineage-20.0-*-UNOFFICIAL-xpeng.zip
```

The exact output directory should be confirmed after `lunch`; use `echo $OUT` or inspect `out/target/product/*`.

## 6. Current probe workflow behavior

`.github/workflows/probe.yml`:

- Runs on `ubuntu-latest`.
- Prints runner facts, installs checksum-verified rclone `1.76.1`, writes `RCLONE_CONFIG` secret to runner-local rclone config, verifies quota, and speed-tests selected remote(s).
- Frees runner disk by deleting preinstalled SDK/tooling directories and Docker images.
- If `sync_probe=true`, runs `scripts/sync-probe.sh` inside `ubuntu:20.04`.
- Publishes `probe-results.md` and optional sync artifacts.

Manual dispatch inputs:

```text
remote: both | onedrive | gpan
speedtest_size_mb: default 256
sync_probe: boolean
```

The workflow is manual-only (`workflow_dispatch`) so pushes do not consume runner minutes. Defaults are `remote=both`, `speedtest_size_mb=256`, `sync_probe=false`.

Sync probe behavior in `scripts/sync-probe.sh`:

1. Installs minimal tools inside `ubuntu:20.04`.
2. Runs `repo init` for `lineage-20.0` and writes the xpeng local manifest.
3. Runs:
   ```bash
   repo sync -c -j8 --force-sync --no-clone-bundle --no-tags --optimized-fetch
   ```
4. Stops the sync if free disk falls below about 8 GiB.
5. Exports `pinned-manifest.xml` and `xpeng-local-manifest.xml`.
6. Measures tree size/file count with `.repo` present.
7. Deletes `.repo`, all `.git` dirs, `pdk`, darwin/windows prebuilts, qemu kernel, and Android emulator prebuilts.
8. Measures cleaned size/file count and available disk.
9. Verifies required device/kernel/vendor/system paths exist.
10. Streams `tar | zstd -1 | wc -c` to measure compressed source size without materializing another huge archive.

The sync probe deliberately streams bulk output to `/artifacts/sync-probe.log` and only emits compact stage lines to the GitHub step log.

## 7. In-flight / pending work at handoff

The first manual sync-probe run (`50122837510`) was accidentally cancelled when a documentation push briefly retriggered the workflow and the concurrency group cancelled the active run. The workflow has since been changed to `workflow_dispatch` only.

Replacement run (completed):

```text
Run ID: 50127736402
URL: https://github.com/liming737-hub/MY-Lineage-test/actions/runs/50127736402
Commit: 7c3a5c7
Inputs: remote=both, speedtest_size_mb=64, sync_probe=true
Status: success (18m54s total; repo sync probe step 13m25s)
Artifact: probe-reports-5 (53.7 KB)
```

Measured sync probe results from `sync-report.txt`:

```text
sync_status=ok seconds=503
tree_bytes_with_repo=104616052065          (~97.4 GiB)
repo_metadata_bytes=27009553685            (~25.2 GiB)
file_count_before_cleanup=1058079
disk_after_sync=size=145G used=117G avail=28G use%=81%
tree_bytes_after_cleanup=70538019689       (~65.7 GiB)
file_count_after_cleanup=1014442
disk_after_cleanup=size=145G used=85G avail=60G use%=59%
required_files_missing=0
source_tar_zstd_level1_bytes=29028020921   (~27.0 GiB)
compress_seconds=219
sync_probe_complete=yes
```

The 8 GiB disk watchdog did **not** trigger: the lowest recorded free space during sync was about 28–32 GiB. `diagnostics.txt` confirms `sync_probe_exit_code=0`. All seven xpeng/sm7325 projects are pinned at the expected revisions in `pinned-manifest.xml`, and all required device/kernel/vendor paths were present.

Artifact files already read: `probe-results.md`, `sync-report.txt`, `pinned-manifest.xml`, `xpeng-local-manifest.xml`, `diagnostics.txt`. Artifact name pattern is `probe-reports-<run_number>`. `sync-probe.log` is removed by the script on exit; its tail survives in `diagnostics.txt`.

## 8. Recommended next steps

### Step 1 — Read sync probe results

Do not start a multi-hour build until `sync-report.txt` answers:

- How long did `repo sync` take?
- How large is `/android` after `.repo`/`.git` cleanup?
- How many files remain?
- How much disk is free after cleanup?
- What is the zstd-compressed source size and compression time?

If sync fails, inspect `diagnostics.txt` and the tail of `sync-probe.log` in the run log/artifact.

### Step 2 — Decide checkpoint backend

Use `gpan:`; it is still clearly faster than `onedrive:` in the latest run (19.18/19.07 vs 3.97/6.88 MiB/s). Plan with the conservative ~19 MiB/s from run `50127736402`, not the older 100 MiB/s download figure: restoring the 27 GiB source snapshot takes about 24 minutes either way at that rate. Keep `onedrive:` only as fallback.

Suggested remote layout:

```text
gpan:los20-xpeng-ci/
  source/
    source-v1.tar.zst
  checkpoints/
    out-<run-id>.tar.zst
  metadata/
    build.env
    manifest.xml
    run-status.txt
  releases/
    final ROM/images/logs
```

### Step 3 — Implement checkpoint/resume carefully

Important filesystem rule:

- Do **not** `rclone mount` Google Drive/OneDrive as a POSIX build filesystem. Android builds need reliable permissions, symlinks, hardlinks, atomic renames, mmap, and high-frequency `stat()`.
- Cloud storage is for archive/checkpoint objects only.

Recommended streaming pattern (no local staging file):

```bash
# upload checkpoint
tar -C /android -cf - out | \
  zstd -T4 -1 -c | \
  rclone rcat "gpan:los20-xpeng-ci/checkpoints/out-${RUN_ID}.tar.zst.tmp"
rclone moveto \
  "gpan:los20-xpeng-ci/checkpoints/out-${RUN_ID}.tar.zst.tmp" \
  "gpan:los20-xpeng-ci/checkpoints/out-${RUN_ID}.tar.zst"

# restore checkpoint
rclone cat "gpan:los20-xpeng-ci/checkpoints/out-${RUN_ID}.tar.zst" | \
  zstd -d -c | \
  tar -C /android -xf -
```

Why stream:

- Avoids needing tens of GB of extra local disk for a checkpoint file.
- Google Drive measured upload is fast enough to make this plausible.
- `tar` preserves mtimes, which matters for ninja/soong incremental behavior.

Suggested state model:

```text
source snapshot v1  -> restored every run
latest out checkpoint -> restored every run
metadata           -> build env, manifest, product, commit, image digest
final artifacts    -> uploaded on successful bacon build
```

### Step 4 — First real build should be a bounded probe

Do not immediately spend the whole 6-hour timeout. A safer first build run:

- restore source snapshot;
- restore latest `out/` if present;
- run `m -j4 bacon` under a controlled timeout, e.g. 4 hours;
- upload a new `out` checkpoint;
- report ninja progress, `out` size, disk free, memory peak, and checkpoint upload time.

Use `ubuntu:20.04` container for compatibility with the LOS20 tree.

### Step 5 — Memory/disk mitigations to try if needed

Runner constraints are severe:

```text
16 GiB RAM advertised, 4 vCPU, ~128G free after cleanup
```

LOS20/Android 13 is materially larger than LOS18.1. If OOM or disk exhaustion occurs:

- Try `m -j3` or `m -j2` before giving up.
- Configure zram or a modest swapfile inside the runner, while watching disk.
- Keep `USE_CCACHE=0` initially; ccache adds disk pressure. If checkpointing works, a dedicated ccache archive may be a later optimization.
- Remove more unused prebuilts only after measuring which directories are large.
- Do not delete `out/` objects manually; ninja needs them for incremental resume.

## 9. Build packages for the real workflow

From the official LineageOS xpeng build page, Ubuntu 20.04 package set should include:

```text
bc bison build-essential ccache curl erofs-utils flex g++-multilib gcc-multilib \
git git-lfs gnupg gperf imagemagick kmod protobuf-compiler python3-protobuf \
lib32readline-dev lib32z1-dev libdw-dev libelf-dev libgnutls28-dev lz4 \
libsdl1.2-dev libssl-dev libxml2 libxml2-utils lzop pngcrush rsync schedtool \
squashfs-tools xsltproc xxd zip zlib1g-dev
```

Ubuntu 20.04 should also get the ncurses compatibility packages if needed:

```text
lib32ncurses5-dev libncurses5 libncurses5-dev
```

LOS20 uses OpenJDK 11 from the source tree, so no system JDK package should be necessary.

## 10. Device/install context

Target phone:

```text
Motorola Edge S30
Model: XT2175-2
codename: xpeng
LineageOS variant: variant2
```

Notes:

- The same `xpeng` codename covers moto g200 5G `XT2175-1` (variant1) and Edge S30 `XT2175-2` (variant2).
- The wiki says LOS20 requires specific Motorola Android 12 firmware, around `S1RXS32.50-13-15` or newer; verify before flashing.
- Earlier work had stock Android 12 on the phone and crDroid 9.20 downloaded locally but not flashed; that is separate from this build experiment.
- Do not flash anything until the self-built LOS20 artifact exists and is verified.

## 11. Security and operational rules

- Never print rclone config, OAuth tokens, refresh tokens, GitHub PATs, CF keys, or signing keys in logs/chat/artifacts.
- Do not list cloud-drive root directories in public workflow logs.
- Do not commit signing keys. For a first build, unsigned/testkey output is acceptable.
- Public repo means workflow logs/artifacts are public; keep outputs free of personal paths/account details where practical.
- Rotate/revoke credentials pasted into chat after the experiment.
- The GitHub PAT previously used for setup should not be reused or stored in the repo.

## 12. Quick commands for the next agent

Clone:

```bash
git clone https://github.com/liming737-hub/MY-Lineage-test.git
cd MY-Lineage-test
```

Check workflow status via GitHub UI:

```text
https://github.com/liming737-hub/MY-Lineage-test/actions
```

Dispatch a sync probe manually:

```text
Actions -> Probe runner and cloud storage -> Run workflow
remote: both
speedtest_size_mb: 256
sync_probe: true
```

Or via API with a token that has `repo`/`workflow` scope:

```bash
curl -X POST \
  -H "Authorization: Bearer $GITHUB_TOKEN" \
  -H "Accept: application/vnd.github+json" \
  https://api.github.com/repos/liming737-hub/MY-Lineage-test/actions/workflows/probe.yml/dispatches \
  -d '{"ref":"main","inputs":{"remote":"both","speedtest_size_mb":"256","sync_probe":true}}'
```

Validate workflow locally if needed:

```bash
# actionlint is useful; the workflow was checked with actionlint v1.7.12.
actionlint .github/workflows/probe.yml
```

## 13. Bottom line

The infrastructure is no longer theoretical:

- `RCLONE_CONFIG` is already in GitHub Actions secrets.
- GitHub runner cleanup leaves about 128 GiB usable.
- Google Drive is fast enough from the runner to be the preferred checkpoint backend.
- The LOS20 xpeng source matrix is pinned in `scripts/sync-probe.sh`.
- Run `50127736402` resolved the source-tree unknown: 65.7 GiB cleaned tree, 27.0 GiB zstd source snapshot, 60 GiB free after cleanup, no watchdog trip.
- The remaining unknowns are `out/` growth, memory pressure under a full `bacon`, and whether tar+zstd checkpoints restore cleanly enough for ninja to resume.

Next concrete deliverable: validate the checkpoint round trip with `checkpoint-probe.yml`, then proceed to a bounded `build.yml` run using `gpan:` and `-j2`.

## 14. Checkpoint implementation added after handoff

- `scripts/checkpoint.sh` — shared streaming helpers: `upload-source`, `restore-source`, `upload-out`, `restore-out`. All use `tar | zstd | rclone rcat` and `rclone cat | zstd -d | tar -x`, with `set -euo pipefail`, `.tmp` + `moveto` atomic publish, and no credential output.
- `scripts/checkpoint-probe.sh` — bounded synthetic round-trip test: builds a 1 GiB tree with fixed mtimes, uploads via the exact checkpoint pipeline, deletes local data, restores, and compares size/mtime manifests. Validates throughput and mtime preservation without a real source sync or build.
- `.github/workflows/checkpoint-probe.yml` — manual-only workflow wrapping the above; installs checksum-verified rclone, writes the `RCLONE_CONFIG` secret to runner-local config, and never prints it.
- `.github/workflows/build.yml` — draft for a bounded real build: restore source snapshot, optionally restore an `out` checkpoint, run `m -j2 bacon` under a hard timeout, stream a new `out` checkpoint, and upload final artifacts. **Not to be dispatched until explicitly approved.**

Checkpoint round-trip probe results (manual run `50328574089`, 1 GiB synthetic tree, `gpan`):

```text
source_bytes=1073741858
upload_seconds=94
download_seconds=34
restored_bytes=1073741858
manifest_match=yes
checkpoint_probe_result=ok
```

The first attempt (`50327791045`) failed `manifest_match=no`: GNU tar's default format truncated mtimes from nanoseconds to whole seconds on restore. `scripts/checkpoint.sh` now uses `tar --format=pax` for both source and `out` uploads, which preserves nanosecond mtimes; the rerun passed with an exact size/mtime/symlink manifest match. Two ~1 GiB synthetic test objects remain under `gpan:los20-xpeng-ci/checkpoints/out-probe-*` and can be deleted later.

Risk ordering after the sync and checkpoint probes: memory (OOM at `-j8`) is the primary risk, checkpoint throughput (effective ~11 MiB/s upload for a 1 GiB random-data stream, 34 s download) is second. Ninja incremental correctness is much more plausible now that mtimes survive a round trip exactly, but still needs a real-target test. Disk alone no longer blocks a bounded build.

## 15. Blocker: Google Drive 429 on large streamed uploads

Two full validation runs failed at the same point (`50327791045` was the earlier mtime failure; the source-seed attempts here are `50330257585` and `50334808515`). Both successfully re-synced the tree:

```text
sync_seconds=655 / 523
tree_bytes_after_cleanup ~70,538,0xx,xxx (~65.7 GiB)
file_count_after_cleanup=1014442
disk after cleanup: 145G, ~56-59G avail
```

Both then failed while uploading the ~27 GiB source snapshot with:

```text
ERROR : source-v1.tar.zst.tmp: Post request rcat error:
googleapi: got HTTP response code 429 ... "your computer or network may be
sending automated queries"
```

The 1 GiB synthetic checkpoint probe (`50328574089`) succeeded, so the failure is size/duration dependent: roughly 1 GiB uploads fine, but the 27 GiB stream hits Google's throttling after a couple of minutes. Increasing `--drive-chunk-size` to 64M and `--retries=20 --low-level-retries=20` did not help; the first attempt also had a read-only rclone config mount, which was fixed (config is now mounted writable), but 429 remained.

Consequence: the earlier conclusion that `gpan:` is a viable checkpoint backend for multi-GB objects is no longer supported. The 1 GiB mechanism and mtime preservation are proven, but cloud checkpointing of a real 27 GiB source tree or a large `out/` tree currently fails from the GitHub-hosted runner.

Remaining options (need a decision before any further dispatch):

1. Skip the source snapshot entirely and re-run `repo sync` at the start of each build (~9-11 min, cheap relative to a 4 h build); still need a solution for `out/`.
2. Try `onedrive:` for checkpoints despite ~3.97 MiB/s (27 GiB ≈ 2 h), or as fallback only.
3. Split checkpoints into ~1 GiB parts with pauses between uploads, then concatenate on restore; unproven and adds complexity.
4. Move to a self-hosted runner with local disk and drop cloud checkpointing.
5. Wait for Google's rate limit to reset and retry, accepting that this may recur on shared GitHub runner IPs.

No further workflow has been dispatched after these two failures.

---

## 16. Successful ModelScope build and GitHub Release

The first complete LineageOS 20 `bacon` build for `xpeng` has now succeeded. The successful build did **not** use the draft GitHub Actions `build.yml`; it was built on a ModelScope Notebook instance after the source snapshot was exported there. This avoided the Google Drive HTTP 429 checkpoint blocker described in section 15.

### Build environment and result

```text
Build host: ModelScope Notebook container
Container limit: 8 CPU cores, about 28-30 GiB RAM, no swap
Build OS: Ubuntu 22.04
Lunch target: lineage_xpeng-userdebug
Final command mode: bacon, primarily JOBS=8
Final result: build_rc=0
Final incremental ninja progress: 1897/1897
Final incremental build time: 1667 seconds
```

The first full build was interrupted shortly before completion by the ModelScope single-instance hard time limit, but a clean `out/` checkpoint had been saved. After rebooting the instance, the source tree and checkpoint were restored and the remaining approximately 1-2% of ninja work completed incrementally. This validates the checkpoint/resume design in a real build, not only in the synthetic probe.

### Required snapshot fixes discovered during the build

The exported source snapshot was buildable only after two small corrections:

1. Two Windows SDK prebuilt files had to be restored because Soong validates module inputs even for Linux builds:

   ```text
   prebuilts/sdk/tools/windows/lld-bin/lld.exe
   prebuilts/sdk/tools/windows/lld-bin/libwinpthread-1.dll
   ```

   They were restored from AOSP `platform/prebuilts/sdk.git`, tag `android-13.0.0_r75`. They are not committed here because `lld.exe` is about 40 MiB and because the files are upstream binaries.

2. `vendor/lineage/config/Android.mk` originally tried to execute `.repo/repo/repo manifest` to generate `build-manifest.xml`. The exported source snapshot intentionally has no `.repo`, so that step failed. The file was patched to emit a minimal valid XML manifest when `.repo` is absent.

A reference copy of the patched make file is now stored in this repository at:

```text
patches/vendor/lineage/config/Android.mk
```

### Published release

GitHub Release:

```text
https://github.com/liming737-hub/MY-Lineage-test/releases/tag/lineage-20.0-20261220-xpeng
```

Release assets:

```text
lineage-20.0-20261220-UNOFFICIAL-xpeng.zip    1,210,073,272 bytes
lineage-20.0-20261220-xpeng-images.zip       1,497,966,055 bytes
SHA256SUMS-20261220.txt
SHA256SUMS-release-assets.txt
```

Primary SHA256 values:

```text
9febdd35f789e3676cf38a47a03344c8bca9f9930b895ffa6d1ef7cbf7aa5514  lineage-20.0-20261220-UNOFFICIAL-xpeng.zip
31ce0664b18a67e5da1fa1725d743ae005481a0d527525d3232d4caec02c0b99  lineage-20.0-20261220-xpeng-images.zip
```

Validation performed before/after upload:

- main ROM zip passed `unzip -t`;
- packaged images zip passed `unzip -t`;
- all four GitHub assets reached `uploaded` state;
- GitHub asset sizes matched the local files exactly;
- the small checksum asset was downloaded again and compared successfully.

### Current hardware status

No successful device installation or boot has been documented yet. The release should therefore still be treated as an unverified test build even though the compile and packaging steps completed successfully. The images package contains a blank `userdata.img`; flashing it erases user data.

### Remaining next steps

1. Confirm required stock firmware on the target device before flashing.
2. Choose and document a safe installation path for the exact device variant.
3. Test boot, recovery, touchscreen, display, modem, audio, camera, fingerprint, Wi-Fi, mobile data, and charging.
4. Only after hardware validation, consider whether further builds should be automated or whether the GitHub Actions workflow should be redesigned around storage that does not hit the Google Drive 429 limit.
