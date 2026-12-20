# MY-Lineage-test

Experimental build workspace for self-built LineageOS 20 for Motorola `xpeng` (primarily Edge S30 / XT2175-2).

## Current status: first build succeeded

The first complete unofficial LineageOS 20 `bacon` build has finished and is published as a GitHub Release:

```text
https://github.com/liming737-hub/MY-Lineage-test/releases/tag/lineage-20.0-20261220-xpeng
```

| Asset | Size | Purpose |
|---|---:|---|
| `lineage-20.0-20261220-UNOFFICIAL-xpeng.zip` | 1,210,073,272 bytes | Main Recovery/OTA installation package |
| `lineage-20.0-20261220-xpeng-images.zip` | 1,497,966,055 bytes | Packaged partition images for advanced/manual use |
| `SHA256SUMS-20261220.txt` | small | Checksums for the main ROM and uncompressed images |
| `SHA256SUMS-release-assets.txt` | small | Checksums for the primary uploaded release assets |

Primary SHA256 values:

```text
9febdd35f789e3676cf38a47a03344c8bca9f9930b895ffa6d1ef7cbf7aa5514  lineage-20.0-20261220-UNOFFICIAL-xpeng.zip
31ce0664b18a67e5da1fa1725d743ae005481a0d527525d3232d4caec02c0b99  lineage-20.0-20261220-xpeng-images.zip
```

Both zip files passed `unzip -t` validation before upload, and the uploaded GitHub asset sizes were verified against the local files.

## Important warnings

- This is an **UNOFFICIAL**, test-key-signed build and does not include Google Mobile Services (GMS).
- It has not yet been proven to boot on hardware in this repository's documentation. Treat it as a test build until a successful installation and boot are documented.
- The primary target is Motorola Edge S30 `XT2175-2`. The `xpeng` codename is also associated with moto g200 5G variants, but variant compatibility must not be assumed without verification.
- The images package contains a blank `userdata.img`; flashing it will erase user data.
- Verify the exact device variant, required stock firmware, bootloader state, partition layout, and installation method before flashing. Back up important data first.

## Repository contents

- `manifests/xpeng.xml` — pinned LOS20 xpeng local manifest used for the source matrix.
- `scripts/` and `.github/workflows/` — GitHub Actions probe/build experiments and checkpoint helpers.
- `patches/vendor/lineage/config/Android.mk` — reference copy of the `build-manifest.xml` fallback patch needed when building from a source snapshot without `.repo` metadata.
- `HANDOFF.md` — detailed experiment log, including the GitHub Actions measurements, cloud-checkpoint blocker, successful ModelScope build, and release record.

## GitHub Actions experiment note

The GitHub Actions workflows are manual-only and are primarily historical/probe infrastructure. The successful 2026-12-20 build was produced on a ModelScope Notebook instance after multi-GiB Google Drive checkpoint uploads from GitHub-hosted runners repeatedly hit HTTP 429 throttling. Do not dispatch the draft Actions build workflow without reading `HANDOFF.md` first.

Do not commit credentials, signing keys, rclone configs, OAuth tokens, or private build keys to this repository.
