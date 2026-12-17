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

Cloud storage speed **from the GitHub Actions runner**, not from a local machine in China:

| Remote | Upload | Download | Recommendation |
|---|---:|---:|---|
| `gpan:` Google Drive | 33.81 MiB/s | 100.29 MiB/s | **Preferred checkpoint backend** |
| `onedrive:` OneDrive | 6.13 MiB/s | 22.82 MiB/s | Too slow for large frequent checkpoints |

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

Replacement run:

```text
Run ID: 50127736402
URL: https://github.com/liming737-hub/MY-Lineage-test/actions/runs/50127736402
Commit: 7c3a5c7
Inputs: remote=both, speedtest_size_mb=64, sync_probe=true
```

Next agent should first check that run’s completion status and download its artifacts:

- `probe-results.md`
- `sync-report.txt`
- `pinned-manifest.xml`
- `xpeng-local-manifest.xml`
- `diagnostics.txt`

Artifact name pattern:

```text
probe-reports-<run_number>
```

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

Use `gpan:` unless new measurements contradict the 33.81/100.29 MiB/s result. Keep `onedrive:` only as fallback.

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
- The remaining unknowns are source-tree size, `out/` growth, memory pressure, and whether tar+zstd checkpoints restore cleanly enough for ninja to resume.

Next concrete deliverable: read the sync probe artifact, then implement `build.yml` with source snapshot + streamed `out` checkpoint/resume using `gpan:`.
